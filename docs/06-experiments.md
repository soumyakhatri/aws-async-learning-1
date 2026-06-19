# Experiments Log

Intentional failures and observations. **Predict first, then run, then record.**

---

## Experiment 1 - Visibility timeout (Step 7) - COMPLETE

See takeaway: receive hides message; delete removes it; redelivery after timeout with new ReceiptHandle.

---

## Experiment 2 - Dead Letter Queue (Step 8)

### Hypothesis

*(Fill in before you run)*

- After ___ failed receives, the message leaves `email-queue` and appears in `email-queue-dlq`.
- While failing on the main queue, `ApproximateReceiveCount` increases each time.

### Steps

1. **Create DLQ + redrive policy** (one-time setup):
   ```powershell
   Set-Location "d:\Learning\AWS Async Processing Lab"
   .\scripts\setup-dlq.ps1
   ```
   Adds `maxReceiveCount=3` - message moves to DLQ after 3 receives without successful delete.

2. **Short visibility timeout** (faster retries):
   ```powershell
   $env:AWS_ACCESS_KEY_ID = "test"
   $env:AWS_SECRET_ACCESS_KEY = "test"
   $env:AWS_DEFAULT_REGION = "us-east-1"
   $env:AWS_ENDPOINT_URL = "http://localhost:4566"

   aws sqs set-queue-attributes `
     --queue-url "http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/email-queue" `
     --attributes VisibilityTimeout=10
   ```

3. **Purge both queues** (clean slate):
   ```powershell
   aws sqs purge-queue --queue-url "<main-queue-url>"
   aws sqs purge-queue --queue-url "<dlq-url>"
   ```

4. In `.env`:
   ```
   EXPERIMENT_ALWAYS_FAIL=true
   EXPERIMENT_SKIP_DELETE=false
   ```
   Add `SQS_DLQ_URL` from setup script output.

5. **One worker only** - restart: `npm run worker`

6. Send **one** message via API

7. Watch worker logs - note `[RECEIVE] ApproximateReceiveCount=1`, then `2`, then `3`

8. After count 3, check queues:
   ```powershell
   aws sqs get-queue-attributes --queue-url "<main-queue-url>" --attribute-names ApproximateNumberOfMessages
   aws sqs get-queue-attributes --queue-url "<dlq-url>" --attribute-names ApproximateNumberOfMessages
   aws sqs receive-message --queue-url "<dlq-url>" --max-number-of-messages 1
   ```

9. **Cleanup:** `EXPERIMENT_ALWAYS_FAIL=false`, restart worker, purge DLQ if needed

### Observed

| Receive attempt | ApproximateReceiveCount | Message on main queue? |
|-----------------|-------------------------|------------------------|
| 1 | 1 | Yes (invisible to others) |
| 2 | 2 | Yes (invisible) |
| 3 | 3 | Yes (invisible) |
| After 3rd failure | - | **Moved to DLQ** (`ApproximateNumberOfMessages=1` on DLQ) |

DLQ body received: `{"to":"simba@mail.com","subject":"welcome"}`

### Takeaway

After `maxReceiveCount=3` failed receives without delete, SQS automatically moved the message to `email-queue-dlq`. The worker never calls a "send to DLQ" API. DLQ lets ops inspect poison messages without blocking the main queue forever.

---

## Experiment 3 - Standard vs FIFO (Step 9)

### Hypothesis

*(Fill in before you run)*

- **Standard queue:** Receive order might differ from send order under load (best-effort ordering).
- **FIFO queue:** With same `MessageGroupId`, receive order will match send order exactly.
- **FIFO dedup:** Identical body sent twice - only one message enqueued (with content-based dedup).

### Part A - Standard queue

```powershell
$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$standardUrl = "http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/email-queue"
aws sqs purge-queue --queue-url $standardUrl

1..5 | ForEach-Object {
  aws sqs send-message --queue-url $standardUrl --message-body "order-$_"
}

aws sqs receive-message --queue-url $standardUrl --max-number-of-messages 10 --wait-time-seconds 1
```

Record body order. Delete messages when done inspecting.

### Part B - FIFO queue

```powershell
.\scripts\setup-fifo-queue.ps1

$fifoUrl = "http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/email-queue.fifo"
aws sqs purge-queue --queue-url $fifoUrl

1..5 | ForEach-Object {
  aws sqs send-message `
    --queue-url $fifoUrl `
    --message-body "order-$_" `
    --message-group-id "email-sim-group-1"
}

aws sqs receive-message --queue-url $fifoUrl --max-number-of-messages 10 --wait-time-seconds 1
```

Expect strict `order-1` ... `order-5`.

### Part C - FIFO deduplication (optional)

```powershell
aws sqs send-message --queue-url $fifoUrl --message-body "duplicate-test" --message-group-id "dedup-group"
aws sqs send-message --queue-url $fifoUrl --message-body "duplicate-test" --message-group-id "dedup-group"
aws sqs get-queue-attributes --queue-url $fifoUrl --attribute-names ApproximateNumberOfMessages
```

Predict count before running (often **1** with content-based dedup).

### Part D - Application dedupe in worker (standard queue)

FIFO dedup blocks duplicate **enqueues**. App dedup blocks duplicate **side effects** (second email) - common on standard queues.

1. In `.env`:
   ```
   APP_DEDUPE=true
   EXPERIMENT_SKIP_DELETE=false
   EXPERIMENT_ALWAYS_FAIL=false
   ```
2. Restart worker: `npm run worker`
3. POST the **same** email twice (two SQS messages, two MessageIds):
   ```powershell
   Invoke-RestMethod -Uri "http://localhost:3000/send-email" -Method POST -ContentType "application/json" -Body '{"to":"dedupe@test.com","subject":"Hello"}'
   Invoke-RestMethod -Uri "http://localhost:3000/send-email" -Method POST -ContentType "application/json" -Body '{"to":"dedupe@test.com","subject":"Hello"}'
   ```
4. Expected worker logs:
   - First: `[EMAIL] ... dedupe@test.com ... Hello`
   - Second: `[DEDUPE] Duplicate email key "dedupe@test.com|Hello" - skipping send, deleting message`

### Observed

*(Fill in after you run)*

| Queue type | Send order | Receive order |
|------------|------------|---------------|
| Standard | 1-5 | |
| FIFO | 1-5 | |
| FIFO dedup | same body x2 | count = |
| App dedupe (Part D) | same POST x2 | 1 `[EMAIL]`, 1 `[DEDUPE]` |

### Takeaway

*(Fill in after you run)*

---

## Experiment 4 - Lambda partial batch failure (Step 2.5)

### Hypothesis

*(Fill in before you run)*

- Lambda receives multiple messages in **one invocation** (batch).
- Messages with subject `FAIL:...` fail; others succeed in the same batch.
- Successful messages are **deleted** from the queue; only the failed one remains (visible again after visibility timeout).

### Steps

1. **Redeploy handler** (after Step 2.5 code changes):
   ```powershell
   .\scripts\deploy-lambda.ps1
   ```

2. **Purge queue** (clean slate):
   ```powershell
   $env:AWS_ACCESS_KEY_ID = "test"
   $env:AWS_SECRET_ACCESS_KEY = "test"
   $env:AWS_DEFAULT_REGION = "us-east-1"
   $env:AWS_ENDPOINT_URL = "http://localhost:4566"

   aws sqs purge-queue --queue-url "http://sqs.us-east-1.localhost.localstack.cloud:4566/000000000000/email-queue"
   ```

3. **Send batch** (4 ok + 1 poison):
   ```powershell
   node scripts/send-batch-test-emails.js
   ```

4. **Watch Lambda logs**:
   ```powershell
   docker ps --format "{{.Names}}" | Select-String lambda | ForEach-Object { docker logs $_ --tail 20 }
   ```

5. **Check queue depth**:
   ```powershell
   aws sqs get-queue-attributes --queue-url "<queue-url>" --attribute-names All `
     --query "Attributes.{Visible:ApproximateNumberOfMessages,NotVisible:ApproximateNumberOfMessagesNotVisible}"
   ```

### Expected observations

- One invocation with `5 record(s)`
- `[BATCH] Success: 4, Failed: 1`
- Four `[EMAIL]` lines for ok messages; one `[ERROR]` for poison
- Queue: `Visible: 0`, `NotVisible: 1` (poison in flight, will retry)

### Takeaway

*(Fill in after you run)*

---

## Planned experiments

| # | Experiment | Phase | Status |
|---|------------|-------|--------|
| 1 | Skip delete - visibility timeout redelivery | Phase 1 Step 7 | Done |
| 2 | Always fail - messages move to DLQ | Phase 1 Step 8 | Done |
| 3 | Standard vs FIFO - ordering and dedup | Phase 1 Step 9 | Done |
| 4 | Lambda partial batch failure | Phase 2 Step 2.5 | Done |
| 5 | Lambda DLQ - poison message after maxReceiveCount | Phase 2 Step 2.6 | Ready |

---

## Experiment 5 - Lambda DLQ (Step 2.6)

### Hypothesis

*(Fill in before you run)*

- One poison message (`FAIL: DLQ experiment`) fails on every Lambda invocation.
- `ApproximateReceiveCount` increases: 1, 2, 3.
- After 3rd failure, **SQS** (not Lambda) moves message to `email-queue-dlq`.

### Steps

1. **Redeploy handler** (logs receive count):
   ```powershell
   .\scripts\deploy-lambda.ps1
   ```

2. **Run experiment** (sets up DLQ, purges, sends poison, watches DLQ):
   ```powershell
   .\scripts\run-lambda-dlq-experiment.ps1
   ```

3. **Watch Lambda logs** (another terminal):
   ```powershell
   docker ps --format "{{.Names}}" | Select-String lambda | ForEach-Object { docker logs $_ -f }
   ```

4. **Inspect DLQ message**:
   ```powershell
   aws sqs receive-message --queue-url "<SQS_DLQ_URL from .env>" --max-number-of-messages 1
   ```

### Expected observations

- `[RECEIVE] ApproximateReceiveCount=1`, then `2`, then `3`
- `[ERROR]` on each attempt for same MessageId
- Script reports `[OK] Message moved to DLQ after 3 failed receives`
- Main queue empty; DLQ has 1 message

### Takeaway

*(Fill in after you run)*

---

## Predictions vs outcomes

| Experiment | Your prediction | Actual outcome |
|------------|-----------------|----------------|
| 1 - Visibility timeout | | |
| 2 - DLQ | 3 failures then DLQ; no manual send | Count 1,2,3 then message in email-queue-dlq |
| 3 - Standard vs FIFO | | |

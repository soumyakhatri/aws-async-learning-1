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

## Planned experiments

| # | Experiment | Phase 1 step | Status |
|---|------------|--------------|--------|
| 1 | Skip delete - visibility timeout redelivery | Step 7 | Done |
| 2 | Always fail - messages move to DLQ | Step 8 | Done |
| 3 | Send to standard vs FIFO - compare ordering | Step 9 | Not started |

---

## Predictions vs outcomes

| Experiment | Your prediction | Actual outcome |
|------------|-----------------|----------------|
| 1 - Visibility timeout | | |
| 2 - DLQ | 3 failures then DLQ; no manual send | Count 1,2,3 then message in email-queue-dlq |

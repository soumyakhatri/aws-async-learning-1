# Lambda Notes

**Phase 2 — in progress (Step 2.6 complete).**

This file tracks learning as we replace the Node.js worker with an AWS Lambda function triggered by SQS.

## Planned topics

- [x] Lambda handler structure (Step 2.1)
- [x] SQS event payload shape (mock event in Step 2.1; real event in Step 2.3)
- [x] LocalStack Lambda deployment (Step 2.2)
- [x] SQS → Lambda event source mapping (Step 2.3)
- [x] Batch processing and partial batch failure reporting (Step 2.5)
- [x] Retries and integration with DLQ (Step 2.6)
- [ ] Local Lambda emulation vs AWS deployment

---

## Milestone Summary — Step 2.1

### What we built

- `src/lambda/handler.js` — Lambda entry point that loops `event.Records`, parses JSON body, logs email
- `scripts/invoke-handler-local.js` — runs handler with a mock SQS event (2 records)
- npm script: `npm run invoke-lambda`

### What you should understand

- **Handler signature:** `(event, context)` — AWS calls this function; you do not poll SQS yourself
- **`event.Records`:** array of messages in one invocation (batch processing)
- **`record.body`:** same JSON string as Phase 1 (`{"to":"...","subject":"..."}`)
- **`context.awsRequestId`:** unique ID per invocation — useful for tracing logs
- **`batchItemFailures: []`:** return value meaning “all messages in this batch succeeded” (used by SQS trigger later)
- **No ReceiveMessage / DeleteMessage in handler** when SQS triggers Lambda — the platform handles that (Step 2.3)

### Push vs pull (Phase 1 vs Phase 2)

| Phase 1 worker | Phase 2 Lambda |
|----------------|----------------|
| Long-running process polls queue | SQS pushes events to Lambda |
| You call `ReceiveMessage` | Lambda receives `event` |
| You call `DeleteMessage` on success | Successful handler return deletes messages (SQS trigger) |

### What would happen in production?

- Same handler code deploys to real AWS Lambda
- CloudWatch Logs capture `[EMAIL]` output automatically
- IAM role on the function grants SQS read/delete permissions
- Event source mapping connects queue → function (managed by AWS)

---

## Milestone Summary — Step 2.2

### What we built

- `docker/docker-compose.yml` — added `lambda,iam` services and Docker socket mount
- `scripts/deploy-lambda.ps1` — zips handler, `create-function` / `update-function-code`, test invoke
- `scripts/mock-sqs-event.json` — shared mock SQS payload for deploy and future tests
- `dist/lambda/function.zip` — generated deployment package (gitignored)

### What you should understand

- **Deployment package:** Lambda runs code from a `.zip` archive, not your repo folder directly
- **`handler.handler`:** file `handler.js` + exported function `handler`
- **Docker socket mount:** LocalStack starts a separate container per Lambda execution (like AWS)
- **`create-function`:** registers function name, runtime, handler, IAM role, and code zip
- **`aws lambda invoke`:** manually triggers the function with a JSON payload (mock SQS event here)
- **Dummy IAM role:** LocalStack accepts `arn:aws:iam::000000000000:role/lambda-role` without creating real IAM

### What would happen in production?

- CI/CD builds zip (or container image) and runs `update-function-code`
- Real IAM role with `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `logs:CreateLogGroup`, etc.
- No Docker socket on your machine — AWS runs Lambda in their managed environment
- Invoke via SQS event source mapping, not manual `lambda invoke`

---

## Milestone Summary — Step 2.3

### What we built

- `scripts/setup-lambda-sqs-trigger.ps1` — creates SQS → Lambda event source mapping, sends test message, verifies queue drains
- `scripts/send-test-email-to-queue.js` — sends test message via Node SDK (same path as Express API)

### What you should understand

- **Event source mapping:** tells Lambda “poll this queue and invoke me when messages arrive”
- **`--event-source-arn`:** the queue ARN (not URL) — identifies which queue triggers the function
- **`--batch-size 10`:** up to 10 messages per Lambda invocation (same `Records` array as mock event)
- **Lambda polls on your behalf:** you no longer run `ReceiveMessage` in application code
- **Successful handler → delete:** when handler returns without error, Lambda/SQS removes messages from the queue
- **`ReportBatchItemFailures`:** required on the mapping when handler returns `{ batchItemFailures: [] }` (enabled in setup script)
- **Stop the Node worker:** worker and Lambda both consume `email-queue` — run only one consumer
- **LocalStack quirk:** AWS CLI `send-message` from PowerShell can mangle JSON bodies; use SDK/API for reliable tests

### Flow after Step 2.3

```
POST /send-email  →  SQS email-queue  →  (event source mapping)  →  Lambda email-processor
```

### What would happen in production?

- Event source mapping created via Console, CLI, Terraform, or SAM
- Lambda execution role needs `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueAttributes`
- AWS manages polling infrastructure — no long-running worker process
- CloudWatch metrics: `Invocations`, `Errors`, `IteratorAge` (lag behind queue)

---

## Milestone Summary — Step 2.4

### What we did

End-to-end test — no new code. Verified the full Phase 2 pipeline:

```
Postman/curl  →  POST /send-email  →  SQS  →  Lambda  →  [EMAIL] log
```

### Procedure

1. **Prerequisites:** LocalStack running, `deploy-lambda.ps1` and `setup-lambda-sqs-trigger.ps1` already run
2. **Stop worker:** `npm run worker` must NOT be running
3. **Start API:** `npm run api` (Terminal 1)
4. **Send request** (Postman or PowerShell):

```powershell
Invoke-RestMethod -Method POST -Uri "http://localhost:3000/send-email" `
  -ContentType "application/json" `
  -Body '{"to":"e2e@example.com","subject":"Step 2.4 end-to-end test"}'
```

5. **Expected API response (HTTP 202):**

```json
{ "message": "Email queued", "messageId": "..." }
```

6. **Check Lambda logs** (within a few seconds):

```powershell
docker ps --format "{{.Names}}" | Select-String lambda | ForEach-Object { docker logs $_ --tail 10 }
```

Expected: `[EMAIL] MessageId: <same id> | To: e2e@example.com | Subject: Step 2.4 end-to-end test`

### What you should understand

- **API is producer-only** — returns 202 immediately; does not wait for Lambda
- **Same message flows through Phase 1 path** — `SendMessage` with JSON body `{ to, subject }`
- **Lambda is the consumer now** — replaces `npm run worker` for this queue
- **MessageId links producer to consumer** — compare API response `messageId` with Lambda log `MessageId`
- **Async by design** — HTTP response and email processing happen in separate processes

### Three processes in Phase 2 (local)

| Process | Role | Command |
|---------|------|---------|
| LocalStack | SQS + Lambda emulator | `docker compose -f docker/docker-compose.yml up -d` |
| Express API | Producer | `npm run api` |
| Lambda | Consumer (via event source mapping) | Deployed in LocalStack — no terminal to run |

### What would happen in production?

- API on API Gateway / ALB; Lambda auto-scales with queue depth
- Client gets 202 quickly; processing happens asynchronously at Lambda scale
- Trace requests via `messageId` in logs (CloudWatch), X-Ray, or structured logging

---

## Milestone Summary — Step 2.5

### What we built

- Updated `src/lambda/handler.js` — per-record try/catch, returns `{ batchItemFailures: [{ itemIdentifier }] }`
- `scripts/send-batch-test-emails.js` — sends 5 messages (4 ok, 1 poison with `FAIL:` subject prefix)
- Experiment hook: subject starting with `FAIL:` throws (simulates poison message)

### What you should understand

- **Batch invocation:** Lambda received **5 records in one invocation** (`event.Records.length === 5`)
- **Without partial batch response:** if one message in a batch fails, the **entire batch** can be retried (all 5 processed again)
- **With `ReportBatchItemFailures`:** return failed message IDs in `batchItemFailures`; **successful messages are deleted**, only failures retry
- **`itemIdentifier`:** must be the SQS `messageId` of the failed record
- **Per-record try/catch:** process each record independently; collect failures instead of throwing from handler

### Verified outcome

```
Lambda invoked - 5 record(s)
[EMAIL] ... Batch test 1 - ok
[EMAIL] ... Batch test 2 - ok
[ERROR] MessageId ... failed: FAIL: poison message
[EMAIL] ... Batch test 4 - ok
[EMAIL] ... Batch test 5 - ok
[BATCH] Success: 4, Failed: 1
```

Queue after: `Visible: 0`, `NotVisible: 1` — poison message in flight, will retry after visibility timeout.

### What would happen in production?

- Always enable `ReportBatchItemFailures` when processing SQS batches
- Avoid re-processing successful messages on partial failure (saves cost, prevents duplicate emails)
- Pair with DLQ (Step 2.6) so poison messages eventually leave the main queue
- Make handlers **idempotent** — retries can still happen

---

---

## Milestone Summary — Step 2.6

### What we built

- Handler logs `ApproximateReceiveCount` (same as Phase 1 worker)
- `scripts/run-lambda-dlq-experiment.ps1` — sets up DLQ, purges queues, sends poison message, watches DLQ

### What you should understand

- **Same DLQ rules as Phase 1** — redrive policy on main queue; SQS moves message after `maxReceiveCount`
- **Lambda never sends to DLQ** — reports failure via `batchItemFailures`; SQS handles the rest
- **Receive count increments** on each failed delivery: 1 → 2 → 3 → DLQ
- **Purge both queues** before experiment — leftover messages from Step 2.5 would confuse results

### Verified outcome

```
ApproximateReceiveCount=1  → [ERROR] FAIL: DLQ experiment
ApproximateReceiveCount=2  → [ERROR] ...
ApproximateReceiveCount=3  → [ERROR] ...
DLQ visible=1, main queue empty
```

### What would happen in production?

- CloudWatch alarm on DLQ depth > 0
- On-call inspects DLQ payload, fixes bug, replays or discards
- Same redrive policy whether consumer is Lambda, ECS, or worker

---

## Current status

**Step 2.6 complete.** Next: Phase 2 wrap-up — local vs AWS comparison (Step 2.7).

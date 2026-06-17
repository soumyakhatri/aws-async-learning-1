# Lambda Notes

**Phase 2 — in progress (Step 2.3 complete).**

This file tracks learning as we replace the Node.js worker with an AWS Lambda function triggered by SQS.

## Planned topics

- [x] Lambda handler structure (Step 2.1)
- [x] SQS event payload shape (mock event in Step 2.1; real event in Step 2.3)
- [x] LocalStack Lambda deployment (Step 2.2)
- [x] SQS → Lambda event source mapping (Step 2.3)
- [ ] Batch processing and partial batch failure reporting (Step 2.5)
- [ ] Retries and integration with DLQ (Step 2.6)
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

## Current status

**Step 2.3 complete.** Next: end-to-end test via Express API (Step 2.4).

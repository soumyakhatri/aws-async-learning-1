# Lambda Notes

**Phase 2 — in progress (Step 2.2 complete).**

This file tracks learning as we replace the Node.js worker with an AWS Lambda function triggered by SQS.

## Planned topics

- [x] Lambda handler structure (Step 2.1)
- [ ] SQS event payload shape (mock event in Step 2.1; real event in Step 2.3)
- [x] LocalStack Lambda deployment (Step 2.2)
- [ ] SQS → Lambda event source mapping (Step 2.3)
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

## Current status

**Step 2.2 complete.** Next: wire SQS → Lambda with event source mapping (Step 2.3).

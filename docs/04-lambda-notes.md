# Lambda Notes

**Phase 2 — in progress (Step 2.1 complete).**

This file tracks learning as we replace the Node.js worker with an AWS Lambda function triggered by SQS.

## Planned topics

- [x] Lambda handler structure (Step 2.1)
- [ ] SQS event payload shape (mock event in Step 2.1; real event in Step 2.3)
- [ ] LocalStack Lambda deployment (Step 2.2)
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

## Current status

**Step 2.1 complete.** Next: enable Lambda in LocalStack and deploy the function (Step 2.2).

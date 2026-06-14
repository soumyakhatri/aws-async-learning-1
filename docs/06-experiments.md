# Experiments Log

Intentional failures and observations. **Predict first, then run, then record.**

---

## How to use this file

For each experiment:

1. **Hypothesis** - What do you think will happen?
2. **Steps** - What you changed or broke
3. **Observed** - What actually happened
4. **Takeaway** - Why SQS behaved that way

---

## Experiment 1 - Visibility timeout (Step 7)

### Hypothesis

*(Fill in before you run)*

- After worker receives a message but skips delete, the message disappears from polling for ___ seconds.
- Then the same message is delivered again with a ___ ReceiptHandle.

### Steps

1. Optional: shorten visibility timeout to 10s for faster results:
   ```powershell
   $env:AWS_ACCESS_KEY_ID = "test"
   $env:AWS_SECRET_ACCESS_KEY = "test"
   $env:AWS_DEFAULT_REGION = "us-east-1"
   $env:AWS_ENDPOINT_URL = "http://localhost:4566"

   aws sqs set-queue-attributes `
     --queue-url "<your-queue-url>" `
     --attributes VisibilityTimeout=10
   ```
2. **Stop all other workers** — only one `npm run worker` process should be running. A second worker (often left over from an earlier run) will delete messages on redelivery and make this experiment look broken.
   ```powershell
   Get-CimInstance Win32_Process -Filter "name = 'node.exe'" |
     Where-Object { $_.CommandLine -like '*worker*' } |
     Select-Object ProcessId, CommandLine
   ```
3. Set `EXPERIMENT_SKIP_DELETE=true` in `.env`
4. Restart worker: `npm run worker` — confirm you see one pid in `Worker started (pid ...)`
5. Purge old messages, then send **one** message via API (`POST /send-email`)
6. Note timestamp when worker logs `[EXPERIMENT] Skipping delete`
7. Watch worker logs until the **same MessageId** appears again (~10s with the timeout above)
8. Check invisible count while waiting:
   ```powershell
   aws sqs get-queue-attributes `
     --queue-url "<your-queue-url>" `
     --attribute-names ApproximateNumberOfMessages `
     --attribute-names ApproximateNumberOfMessagesNotVisible
   ```
   (Do not comma-separate attribute names — LocalStack returns `InvalidAttributeName`.)
9. After experiment: set `EXPERIMENT_SKIP_DELETE=false`, restart worker, delete straggler messages

### Observed

*(Fill in after you run)*

| Event | Timestamp / notes |
|-------|-------------------|
| First receive | |
| Message invisible (NotVisible = 1) | |
| Second receive (redelivery) | |
| Seconds between first and second receive | |

### Takeaway

*(Fill in after you run)*

---

## Planned experiments

| # | Experiment | Phase 1 step | Status |
|---|------------|--------------|--------|
| 1 | Skip delete - visibility timeout redelivery | Step 7 | **Run this now** |
| 2 | Worker always fails - messages move to DLQ | Step 8 | Not started |
| 3 | Send to standard vs FIFO - compare ordering | Step 9 | Not started |

---

## Predictions vs outcomes

| Experiment | Your prediction | Actual outcome |
|------------|-----------------|----------------|
| 1 - Visibility timeout | | |

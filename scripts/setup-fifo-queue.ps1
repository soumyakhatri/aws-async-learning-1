# Step 9 - Create FIFO queue for standard vs FIFO comparison
# Run from project root: .\scripts\setup-fifo-queue.ps1

$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$fifoName = "email-queue.fifo"

Write-Host "Creating FIFO queue: $fifoName"
Write-Host "(FIFO queue names MUST end with .fifo)"

aws sqs create-queue `
  --queue-name $fifoName `
  --attributes FifoQueue=true,ContentBasedDeduplication=true | Out-Null

$fifoUrl = aws sqs get-queue-url --queue-name $fifoName --query QueueUrl --output text

Write-Host "FIFO URL: $fifoUrl"
Write-Host ""
Write-Host "Add to .env:"
Write-Host "SQS_FIFO_QUEUE_URL=$fifoUrl"
Write-Host ""
Write-Host "FIFO sends require --message-group-id (see docs/06-experiments.md Experiment 3)"
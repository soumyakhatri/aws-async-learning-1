# Phase 2 Step 2.6 - Lambda DLQ experiment
# Run from project root: .\scripts\run-lambda-dlq-experiment.ps1
# Prerequisites: Lambda deployed, event source mapping enabled, worker stopped

$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$visibilityTimeout = 10
$maxReceiveCount = 3
$poisonSubject = "FAIL: DLQ experiment"

Write-Host "=== Step 2.6: Lambda DLQ experiment ==="
Write-Host ""

Write-Host "1. Ensuring DLQ and redrive policy (maxReceiveCount=$maxReceiveCount)..."
& (Join-Path $PSScriptRoot "setup-dlq.ps1")

$mainUrl = aws sqs get-queue-url --queue-name email-queue --query QueueUrl --output text
$dlqUrl = aws sqs get-queue-url --queue-name email-queue-dlq --query QueueUrl --output text

Write-Host ""
Write-Host "2. Setting visibility timeout to ${visibilityTimeout}s (faster retries)..."
aws sqs set-queue-attributes `
  --queue-url $mainUrl `
  --attributes VisibilityTimeout=$visibilityTimeout | Out-Null

Write-Host "3. Purging main queue and DLQ (clean slate)..."
aws sqs purge-queue --queue-url $mainUrl | Out-Null
aws sqs purge-queue --queue-url $dlqUrl | Out-Null
Start-Sleep -Seconds 2

Write-Host "4. Sending one poison message..."
Write-Host "   Subject: $poisonSubject"
$sendOutput = node (Join-Path $PSScriptRoot "send-test-email-to-queue.js") $mainUrl "dlq-test@example.com" $poisonSubject | ConvertFrom-Json
Write-Host "   MessageId: $($sendOutput.messageId)"

Write-Host ""
Write-Host "5. Watching for message to move to DLQ (up to 90s)..."
Write-Host "   Open Lambda logs in another terminal:"
Write-Host "   docker ps --format ""{{.Names}}"" | Select-String lambda | ForEach-Object { docker logs `$_ -f }"
Write-Host ""

$movedToDlq = $false
for ($i = 0; $i -lt 18; $i++) {
  Start-Sleep -Seconds 5
  $mainVisible = aws sqs get-queue-attributes --queue-url $mainUrl --attribute-names ApproximateNumberOfMessages --query "Attributes.ApproximateNumberOfMessages" --output text
  $mainNotVisible = aws sqs get-queue-attributes --queue-url $mainUrl --attribute-names ApproximateNumberOfMessagesNotVisible --query "Attributes.ApproximateNumberOfMessagesNotVisible" --output text
  $dlqVisible = aws sqs get-queue-attributes --queue-url $dlqUrl --attribute-names ApproximateNumberOfMessages --query "Attributes.ApproximateNumberOfMessages" --output text

  Write-Host "   [$($i * 5)s] main visible=$mainVisible notVisible=$mainNotVisible | DLQ visible=$dlqVisible"

  if ($dlqVisible -ge "1") {
    $movedToDlq = $true
    break
  }
}

Write-Host ""
if ($movedToDlq) {
  Write-Host "[OK] Message moved to DLQ after $maxReceiveCount failed receives."
  Write-Host "     SQS moved it automatically - Lambda did NOT send to DLQ."
} else {
  Write-Host "[WARN] DLQ still empty. Check Lambda logs for ApproximateReceiveCount 1, 2, 3."
  Write-Host "       Experiment may need more time or handler may not be failing."
}

Write-Host ""
Write-Host "Inspect DLQ message:"
Write-Host "  aws sqs receive-message --queue-url $dlqUrl --max-number-of-messages 1"
Write-Host ""
Write-Host "Done."
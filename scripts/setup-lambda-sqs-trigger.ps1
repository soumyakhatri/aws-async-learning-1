# Phase 2 Step 2.3 - Wire SQS queue to Lambda (event source mapping)
# Run from project root: .\scripts\setup-lambda-sqs-trigger.ps1
# Prerequisites: LocalStack running, .\scripts\deploy-lambda.ps1 completed

$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$queueName = "email-queue"
$functionName = "email-processor"
$batchSize = 10

Write-Host "Checking Lambda function: $functionName"
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
aws lambda get-function --function-name $functionName 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  $ErrorActionPreference = $prevEap
  throw "Lambda function '$functionName' not found. Run .\scripts\deploy-lambda.ps1 first."
}
$ErrorActionPreference = $prevEap

Write-Host "Ensuring SQS queue exists: $queueName"
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
aws sqs get-queue-url --queue-name $queueName 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
  Write-Host "Queue not found - creating $queueName"
  aws sqs create-queue --queue-name $queueName | Out-Null
}
$ErrorActionPreference = $prevEap

$queueUrl = aws sqs get-queue-url --queue-name $queueName --query QueueUrl --output text
$queueArn = aws sqs get-queue-attributes --queue-url $queueUrl --attribute-names QueueArn --query "Attributes.QueueArn" --output text

Write-Host "Queue URL: $queueUrl"
Write-Host "Queue ARN: $queueArn"

$mappingUuid = $null
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$existingMappings = aws lambda list-event-source-mappings --function-name $functionName --output json | ConvertFrom-Json
$ErrorActionPreference = $prevEap

foreach ($mapping in $existingMappings.EventSourceMappings) {
  if ($mapping.EventSourceArn -eq $queueArn) {
    $mappingUuid = $mapping.UUID
    break
  }
}

if ($mappingUuid) {
  Write-Host "Event source mapping already exists (UUID: $mappingUuid)"
  $responseTypes = aws lambda get-event-source-mapping --uuid $mappingUuid --query "FunctionResponseTypes" --output json | ConvertFrom-Json
  if ($responseTypes -notcontains "ReportBatchItemFailures") {
    Write-Host "Enabling ReportBatchItemFailures (required for handler return value)..."
    aws lambda update-event-source-mapping `
      --uuid $mappingUuid `
      --function-response-types ReportBatchItemFailures | Out-Null
  }
} else {
  Write-Host "Creating event source mapping: $queueName -> $functionName"
  $createResult = aws lambda create-event-source-mapping `
    --function-name $functionName `
    --event-source-arn $queueArn `
    --batch-size $batchSize `
    --function-response-types ReportBatchItemFailures `
    --enabled | ConvertFrom-Json
  $mappingUuid = $createResult.UUID
  Write-Host "Created mapping UUID: $mappingUuid"
}

Write-Host "Waiting for mapping to become Enabled..."
$enabled = $false
for ($i = 0; $i -lt 30; $i++) {
  $state = aws lambda get-event-source-mapping --uuid $mappingUuid --query State --output text
  if ($state -eq "Enabled") {
    $enabled = $true
    break
  }
  Start-Sleep -Seconds 1
}
if (-not $enabled) {
  throw "Event source mapping did not become Enabled. Check LocalStack logs."
}

Write-Host ""
Write-Host "Sending test message to queue (via Node SDK, same as Express API)..."
$sendOutput = node (Join-Path $PSScriptRoot "send-test-email-to-queue.js") $queueUrl | ConvertFrom-Json
Write-Host "Sent MessageId: $($sendOutput.messageId)"

Write-Host "Waiting for Lambda to process (up to 30s)..."
$processed = $false
for ($i = 0; $i -lt 15; $i++) {
  Start-Sleep -Seconds 2
  $visible = aws sqs get-queue-attributes --queue-url $queueUrl --attribute-names ApproximateNumberOfMessages --query "Attributes.ApproximateNumberOfMessages" --output text
  if ($visible -eq "0") {
    $processed = $true
    break
  }
  Write-Host "  Messages visible: $visible"
}

Write-Host ""
if ($processed) {
  Write-Host "[OK] Queue is empty - Lambda likely processed the test message."
  Write-Host "Check LocalStack logs for [EMAIL] output:"
  Write-Host "  docker compose -f docker/docker-compose.yml logs localstack --tail 50"
} else {
  Write-Host "[WARN] Message may still be in queue. Check mapping state and LocalStack logs."
}

Write-Host ""
Write-Host "Done. Update .env if needed:"
Write-Host "SQS_QUEUE_URL=$queueUrl"
Write-Host "LAMBDA_FUNCTION_NAME=$functionName"
Write-Host ""
Write-Host "Stop the Phase 1 worker (npm run worker) before testing - both consume the same queue."
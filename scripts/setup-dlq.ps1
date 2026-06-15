# Step 8 - Create DLQ and attach redrive policy to email-queue
# Run from project root: .\scripts\setup-dlq.ps1

$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$mainQueueName = "email-queue"
$dlqName = "email-queue-dlq"
$maxReceiveCount = "3"

Write-Host "Creating DLQ: $dlqName"
aws sqs create-queue --queue-name $dlqName | Out-Null

$dlqUrl = aws sqs get-queue-url --queue-name $dlqName --query QueueUrl --output text
$dlqArn = aws sqs get-queue-attributes --queue-url $dlqUrl --attribute-names QueueArn --query "Attributes.QueueArn" --output text

Write-Host "DLQ URL:  $dlqUrl"
Write-Host "DLQ ARN:  $dlqArn"

$mainUrl = aws sqs get-queue-url --queue-name $mainQueueName --query QueueUrl --output text

$inputJson = @"
{
  "QueueUrl": "$mainUrl",
  "Attributes": {
    "RedrivePolicy": "{\"deadLetterTargetArn\":\"$dlqArn\",\"maxReceiveCount\":\"$maxReceiveCount\"}"
  }
}
"@

$tempFile = Join-Path $PSScriptRoot "set-redrive-policy.generated.json"
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($tempFile, $inputJson, $utf8NoBom)

Write-Host "Attaching redrive policy (maxReceiveCount=$maxReceiveCount)..."
Push-Location $PSScriptRoot
aws sqs set-queue-attributes --cli-input-json file://set-redrive-policy.generated.json
Pop-Location

Write-Host "Done. Add to .env:"
Write-Host "SQS_DLQ_URL=$dlqUrl"
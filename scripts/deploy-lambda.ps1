# Phase 2 Step 2.2 - Package handler, deploy to LocalStack Lambda, test invoke
# Run from project root: .\scripts\deploy-lambda.ps1

$ErrorActionPreference = "Stop"

$env:AWS_ACCESS_KEY_ID = "test"
$env:AWS_SECRET_ACCESS_KEY = "test"
$env:AWS_DEFAULT_REGION = "us-east-1"
$env:AWS_ENDPOINT_URL = "http://localhost:4566"

$functionName = "email-processor"
$runtime = "nodejs22.x"
$handler = "handler.handler"
$roleArn = "arn:aws:iam::000000000000:role/lambda-role"

$projectRoot = Split-Path $PSScriptRoot -Parent
$handlerSource = Join-Path $projectRoot "src\lambda\handler.js"
$distDir = Join-Path $projectRoot "dist\lambda"
$zipPath = Join-Path $distDir "function.zip"
$responsePath = Join-Path $distDir "invoke-response.json"
$payloadPath = Join-Path $PSScriptRoot "mock-sqs-event.json"

if (-not (Test-Path $handlerSource)) {
  throw "Handler not found: $handlerSource"
}

Write-Host "Packaging Lambda deployment zip..."
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

$stageDir = Join-Path $distDir "stage"
if (Test-Path $stageDir) { Remove-Item $stageDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stageDir | Out-Null
Copy-Item $handlerSource (Join-Path $stageDir "handler.js")
Compress-Archive -Path (Join-Path $stageDir "handler.js") -DestinationPath $zipPath -Force
Remove-Item $stageDir -Recurse -Force

Write-Host "Zip created: $zipPath"

$functionExists = $false
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
aws lambda get-function --function-name $functionName 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) { $functionExists = $true }
$ErrorActionPreference = $prevEap

if ($functionExists) {
  Write-Host "Updating existing function: $functionName"
  aws lambda update-function-code `
    --function-name $functionName `
    --zip-file "fileb://$zipPath" | Out-Null
} else {
  Write-Host "Creating function: $functionName"
  aws lambda create-function `
    --function-name $functionName `
    --runtime $runtime `
    --handler $handler `
    --role $roleArn `
    --zip-file "fileb://$zipPath" | Out-Null
}

Write-Host "Waiting for function to become Active..."
$ready = $false
for ($i = 0; $i -lt 30; $i++) {
  $state = aws lambda get-function-configuration --function-name $functionName --query State --output text
  if ($state -eq "Active") {
    $ready = $true
    break
  }
  Start-Sleep -Seconds 1
}
if (-not $ready) {
  throw "Function did not become Active in time. Check: docker compose -f docker/docker-compose.yml logs localstack"
}

Write-Host "Invoking function with mock SQS event..."
aws lambda invoke `
  --function-name $functionName `
  --payload "file://$payloadPath" `
  --cli-binary-format raw-in-base64-out `
  $responsePath | Out-Null

Write-Host ""
Write-Host "Invoke response:"
Get-Content $responsePath
Write-Host ""
Write-Host "Done. Function name: $functionName"
Write-Host "Add to .env: LAMBDA_FUNCTION_NAME=$functionName"
Write-Host ""
Write-Host "View Lambda logs (CloudWatch in LocalStack):"
Write-Host "  aws logs describe-log-groups --endpoint-url http://localhost:4566"
$ErrorActionPreference = 'Stop'
$workspace = 'J:\Manager-microservices - Copy'
$region = 'us-east-1'
$registry = '054037095388.dkr.ecr.us-east-1.amazonaws.com'
$tag = 'latest'
Set-Location $workspace
$logDir = Join-Path $workspace 'build-logs'
if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir | Out-Null }
$services = @(
  [pscustomobject]@{Type='spring'; Repo='agent1-inventory-service'; Dir='agent1/inventoryService'},
  [pscustomobject]@{Type='spring'; Repo='agent1-order-service'; Dir='agent1/orderService'},
  [pscustomobject]@{Type='spring'; Repo='agent1-product-service'; Dir='agent1/productService'},
  [pscustomobject]@{Type='spring'; Repo='agent1-revenue-service'; Dir='agent1/revenueService'},
  [pscustomobject]@{Type='spring'; Repo='agent2-inventory-service'; Dir='agent2/inventoryService'},
  [pscustomobject]@{Type='spring'; Repo='agent2-order-service'; Dir='agent2/orderService'},
  [pscustomobject]@{Type='spring'; Repo='agent2-product-service'; Dir='agent2/productService'},
  [pscustomobject]@{Type='spring'; Repo='agent2-revenue-service'; Dir='agent2/revenueService'},
  [pscustomobject]@{Type='spring'; Repo='manager-central-api-gateway'; Dir='manager/centralAPIGateway'},
  [pscustomobject]@{Type='spring'; Repo='manager-data-aggregation-service'; Dir='manager/dataAggregationService'},
  [pscustomobject]@{Type='spring'; Repo='manager-master-data-service'; Dir='manager/masterDataService'},
  [pscustomobject]@{Type='web'; Repo='agent1-web'; Dir='web/agent1-web'},
  [pscustomobject]@{Type='web'; Repo='agent2-web'; Dir='web/agent2-web'},
  [pscustomobject]@{Type='web'; Repo='manager-web'; Dir='web/manager-web'}
)
$success = New-Object System.Collections.Generic.List[string]
$failures = New-Object System.Collections.Generic.List[string]
aws ecr get-login-password --region $region | docker login --username AWS --password-stdin $registry | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'ECR login failed' }
foreach ($svc in $services) {
  $repo = $svc.Repo
  $dir = $svc.Dir
  $type = $svc.Type
  $image = "$registry/$repo`:$tag"
  Write-Host "BUILDING $repo"
  aws ecr describe-repositories --region $region --repository-names $repo *> $null
  if ($LASTEXITCODE -ne 0) {
    aws ecr create-repository --region $region --repository-name $repo | Out-Null
    if ($LASTEXITCODE -ne 0) { $failures.Add("Repo=$repo; Step=create-repository; Command=aws ecr create-repository --region $region --repository-name $repo") | Out-Null; continue }
  }
  $buildLog = Join-Path $logDir "$repo-build.log"
  if ($type -eq 'spring') {
    & docker build -q -f infra/docker/Dockerfile.spring-boot --build-arg "SERVICE_DIR=$dir" -t $image . 2>&1 | Tee-Object -FilePath $buildLog | Out-Null
  } else {
    & docker build -q -f infra/docker/Dockerfile.web-static --build-arg "APP_DIR=$dir" -t $image . 2>&1 | Tee-Object -FilePath $buildLog | Out-Null
  }
  if ($LASTEXITCODE -ne 0) {
    $err = (Get-Content $buildLog -Tail 20) -join ' | '
    $failures.Add("Repo=$repo; Step=build; Command=docker build ...; Error=$err") | Out-Null
    continue
  }
  docker push $image | Out-Null
  if ($LASTEXITCODE -ne 0) {
    $failures.Add("Repo=$repo; Step=push; Command=docker push $image") | Out-Null
    continue
  }
  $success.Add($repo) | Out-Null
}
Write-Host '=== SUMMARY ==='
Write-Host ('SUCCESS: ' + ($success -join ', '))
if ($failures.Count -gt 0) { Write-Host 'FAILURES:'; $failures | ForEach-Object { Write-Host $_ } } else { Write-Host 'FAILURES: none' }

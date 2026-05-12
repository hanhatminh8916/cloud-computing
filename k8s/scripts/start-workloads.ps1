# =============================================================================
# START WORKLOADS — Wake Manager Microservices on EKS
#
# Restores deployments from saved state, re-applies ingress, and waits for rollout.
# Must be run after stop-workloads.ps1 (expects workload-state.json).
#
# Usage:
#   .\start-workloads.ps1
#   .\start-workloads.ps1 -ClusterName microservices-cluster -Region us-east-1
# =============================================================================

[CmdletBinding()]
param(
    [string]$ClusterName = $(if ($env:CLUSTER_NAME) { $env:CLUSTER_NAME } else { "microservices-cluster" }),
    [string]$Region = $(if ($env:AWS_REGION) { $env:AWS_REGION } else { "us-east-1" }),
    [string]$K8sRoot = $(Join-Path $PSScriptRoot ".."),
    [string]$StateFile = $(Join-Path $PSScriptRoot ".." "workload-state.json")
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path $StateFile)) {
    throw "State file not found: $StateFile. Run stop-workloads.ps1 first."
}

$state = Get-Content $StateFile -Raw | ConvertFrom-Json

# Ensure cluster context
aws eks update-kubeconfig --name $ClusterName --region $Region | Out-Null

Write-Host "==============================" -ForegroundColor Cyan
Write-Host " STARTING WORKLOADS (WAKE)   " -ForegroundColor Cyan
Write-Host " Cluster : $ClusterName"
Write-Host " Region  : $Region"
Write-Host "==============================" -ForegroundColor Cyan

# Restore replica counts
foreach ($ns in $state.PSObject.Properties.Name) {
    Write-Host "[$ns] Restoring deployments..." -ForegroundColor Yellow
    foreach ($d in $state.$ns.PSObject.Properties.Name) {
        $replicas = $state.$ns.$d
        Write-Host "  $d -> $replicas replicas"
        kubectl scale deployment $d --replicas=$replicas -n $ns | Out-Null
    }
}

# Re-apply ingress
$ingressFile = Join-Path $K8sRoot "manager\central-api-gateway.yaml"
if (Test-Path $ingressFile) {
    Write-Host "[manager] Re-applying ingress..." -ForegroundColor Yellow
    kubectl apply -f $ingressFile | Out-Null
} else {
    Write-Warning "Ingress manifest not found at $ingressFile. You may need to apply it manually."
}

# Re-apply HPA manifests (embedded in deployment yaml files)
$hpaFiles = @(
    (Join-Path $K8sRoot "manager\central-api-gateway.yaml"),
    (Join-Path $K8sRoot "manager\data-aggregation-service.yaml"),
    (Join-Path $K8sRoot "manager\master-data-service.yaml"),
    (Join-Path $K8sRoot "manager\agent1-web.yaml"),
    (Join-Path $K8sRoot "manager\agent2-web.yaml"),
    (Join-Path $K8sRoot "manager\manager-web.yaml"),
    (Join-Path $K8sRoot "agent1\inventory-service.yaml"),
    (Join-Path $K8sRoot "agent1\order-service.yaml"),
    (Join-Path $K8sRoot "agent1\product-service.yaml"),
    (Join-Path $K8sRoot "agent1\revenue-service.yaml"),
    (Join-Path $K8sRoot "agent2\inventory-service.yaml"),
    (Join-Path $K8sRoot "agent2\order-service.yaml"),
    (Join-Path $K8sRoot "agent2\product-service.yaml"),
    (Join-Path $K8sRoot "agent2\revenue-service.yaml")
)

foreach ($f in $hpaFiles) {
    if (Test-Path $f) {
        Write-Host "Applying HPA from: $f" -ForegroundColor DarkGray
        kubectl apply -f $f | Out-Null
    }
}

# Wait for critical deployments to be ready
Write-Host "Waiting for rollouts..." -ForegroundColor Cyan
$namespaces = @("agent1", "agent2", "manager")
foreach ($ns in $namespaces) {
    $deploys = kubectl get deployments -n $ns -o jsonpath='{.items[*].metadata.name}' 2>$null
    if ($deploys) {
        foreach ($d in $deploys -split " ") {
            if ($d) {
                kubectl rollout status "deployment/$d" -n $ns --timeout=180s | Out-Null
                Write-Host "  $ns/$d ready" -ForegroundColor Green
            }
        }
    }
}

Write-Host ""
Write-Host "============ WAKE COMPLETE ============" -ForegroundColor Green
Write-Host "Workloads restored. ALB will be recreated in a few minutes."
Write-Host "Check ingress hostname with: kubectl get ingress -n manager"
Write-Host "=======================================" -ForegroundColor Green

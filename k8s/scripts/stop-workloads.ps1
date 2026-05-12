# =============================================================================
# STOP WORKLOADS — Hibernate Manager Microservices on EKS
#
# Scales all app deployments to 0 and removes Ingress/ALB to cut costs.
# Preserves namespaces, secrets, configmaps, and IAM/RBAC setup.
# Saves replica counts so start-workloads.ps1 can restore them.
#
# Usage:
#   .\stop-workloads.ps1
#   .\stop-workloads.ps1 -ClusterName microservices-cluster -Region us-east-1
# =============================================================================

[CmdletBinding()]
param(
    [string]$ClusterName = $(if ($env:CLUSTER_NAME) { $env:CLUSTER_NAME } else { "microservices-cluster" }),
    [string]$Region = $(if ($env:AWS_REGION) { $env:AWS_REGION } else { "us-east-1" }),
    [string]$StateFile = $(Join-Path $PSScriptRoot ".." "workload-state.json")
)

$ErrorActionPreference = "Stop"

# Ensure cluster context
aws eks update-kubeconfig --name $ClusterName --region $Region | Out-Null

Write-Host "==============================" -ForegroundColor Cyan
Write-Host " STOPPING WORKLOADS (HIBERNATE)" -ForegroundColor Cyan
Write-Host " Cluster : $ClusterName"
Write-Host " Region  : $Region"
Write-Host "==============================" -ForegroundColor Cyan

$namespaces = @("agent1", "agent2", "manager")
$state = @{}

foreach ($ns in $namespaces) {
    Write-Host "[$ns] Saving current replica counts..." -ForegroundColor Yellow
    $deployments = kubectl get deployments -n $ns -o json 2>$null | ConvertFrom-Json
    if (-not $deployments) { continue }

    $state[$ns] = @{}
    foreach ($d in $deployments.items) {
        $name = $d.metadata.name
        $replicas = if ($d.spec.replicas -ne $null) { $d.spec.replicas } else { 1 }
        $state[$ns][$name] = $replicas
        Write-Host "  $name = $replicas"
    }
}

# Save state to JSON
$state | ConvertTo-Json -Depth 5 | Set-Content -Path $StateFile -Encoding UTF8
Write-Host "State saved to: $StateFile" -ForegroundColor Green

# Scale all deployments to 0
foreach ($ns in $namespaces) {
    Write-Host "[$ns] Scaling deployments to 0..." -ForegroundColor Yellow
    kubectl scale --all deployments --replicas=0 -n $ns | Out-Null
}

# Remove ingress to delete ALB and stop ALB charges
Write-Host "[manager] Removing Ingress (ALB will be deleted)..." -ForegroundColor Yellow
kubectl delete ingress -n manager --all --ignore-not-found | Out-Null

# Remove HPA to prevent auto-scaling during hibernate
foreach ($ns in $namespaces) {
    Write-Host "[$ns] Removing HPA..." -ForegroundColor Yellow
    kubectl delete hpa --all -n $ns --ignore-not-found | Out-Null
}

Write-Host ""
Write-Host "============ HIBERNATE COMPLETE ============" -ForegroundColor Green
Write-Host "Pods are scaled to 0. ALB ingress removed."
Write-Host "Remaining charges: EKS control plane + EC2 nodes (if any)."
Write-Host "To fully stop nodes, run eksctl scale nodegroup or delete cluster."
Write-Host "To restart, run: .\start-workloads.ps1"
Write-Host "============================================" -ForegroundColor Green

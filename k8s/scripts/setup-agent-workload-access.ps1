# =============================================================================
# SETUP AGENT WORKLOAD ACCESS — Manager Microservices (AWS EKS)
#
# Creates 2 IAM users and scopes their Kubernetes access by namespace:
# - Agent1 user -> namespace agent1
# - Agent2 user -> namespace agent2
#
# What this script does:
# 1) Ensure IAM users exist
# 2) Attach minimal EKS access IAM policy (DescribeCluster + AccessKubernetesApi)
# 3) Create/ensure EKS access entries with dedicated kubernetes groups
# 4) Apply namespace Role + RoleBinding for each group
#
# Usage:
#   .\setup-agent-workload-access.ps1
#   .\setup-agent-workload-access.ps1 -ClusterName microservices-cluster -Region us-east-1
# =============================================================================

[CmdletBinding()]
param(
    [string]$ClusterName = $(if ($env:CLUSTER_NAME) { $env:CLUSTER_NAME } else { "microservices-cluster" }),
    [string]$Region = $(if ($env:AWS_REGION) { $env:AWS_REGION } else { "us-east-1" }),
    [string]$Agent1UserName = "agt1opsr0001",
    [string]$Agent2UserName = "agt2opsr0001"
)

$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

function Require-Command {
    param([string]$Name)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Required command not found: $Name"
    }
}

function Ensure-IamUser {
    param([string]$UserName)

    aws iam get-user --user-name $UserName 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "Creating IAM user: $UserName" -ForegroundColor Yellow
        aws iam create-user --user-name $UserName | Out-Null
    } else {
        Write-Host "IAM user already exists: $UserName" -ForegroundColor DarkGray
    }
}

function Ensure-IamPolicy {
    param(
        [string]$PolicyName,
        [string]$PolicyDocumentJson
    )

    $policyArn = aws iam list-policies --scope Local --query "Policies[?PolicyName=='$PolicyName'] | [0].Arn" --output text 2>$null
    if (-not $policyArn -or $policyArn -eq "None") {
        $tmpFile = Join-Path $env:TEMP ("iam-policy-" + [Guid]::NewGuid().ToString() + ".json")
        $PolicyDocumentJson | Set-Content -Path $tmpFile -Encoding UTF8
        aws iam create-policy --policy-name $PolicyName --policy-document "file://$tmpFile" | Out-Null
        Remove-Item $tmpFile -Force -ErrorAction SilentlyContinue
        $policyArn = aws iam list-policies --scope Local --query "Policies[?PolicyName=='$PolicyName'] | [0].Arn" --output text 2>$null
    }

    if (-not $policyArn -or $policyArn -eq "None") {
        throw "Unable to resolve policy ARN for $PolicyName"
    }

    return [string]$policyArn
}

function Ensure-UserPolicyAttachment {
    param(
        [string]$UserName,
        [string]$PolicyArn
    )

    $attached = aws iam list-attached-user-policies --user-name $UserName --query "AttachedPolicies[?PolicyArn=='$PolicyArn'] | [0].PolicyArn" --output text 2>$null
    if (-not $attached -or $attached -eq "None") {
        aws iam attach-user-policy --user-name $UserName --policy-arn $PolicyArn | Out-Null
        Write-Host "Attached policy to $UserName" -ForegroundColor Yellow
    } else {
        Write-Host "Policy already attached to $UserName" -ForegroundColor DarkGray
    }
}

function Ensure-EksAccessEntry {
    param(
        [string]$ClusterName,
        [string]$Region,
        [string]$PrincipalArn,
        [string]$KubernetesGroup
    )

    aws eks describe-access-entry --cluster-name $ClusterName --region $Region --principal-arn $PrincipalArn 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) {
        aws eks create-access-entry --cluster-name $ClusterName --region $Region --principal-arn $PrincipalArn --type STANDARD --kubernetes-groups $KubernetesGroup | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to create EKS access entry for $PrincipalArn"
        }
        Write-Host "Created EKS access entry for $PrincipalArn" -ForegroundColor Yellow
    } else {
        aws eks update-access-entry --cluster-name $ClusterName --region $Region --principal-arn $PrincipalArn --kubernetes-groups $KubernetesGroup | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "Failed to update EKS access entry for $PrincipalArn"
        }
        Write-Host "Updated EKS access entry for $PrincipalArn" -ForegroundColor DarkGray
    }
}

function Apply-NamespaceRbac {
    param(
        [string]$Namespace,
        [string]$GroupName,
        [string]$RoleName,
        [string]$BindingName
    )

    $yaml = @"
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: $RoleName
  namespace: $Namespace
rules:
  - apiGroups: ["*"]
    resources: ["*"]
    verbs: ["*"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: $BindingName
  namespace: $Namespace
subjects:
  - kind: Group
    name: $GroupName
    apiGroup: rbac.authorization.k8s.io
roleRef:
  kind: Role
  name: $RoleName
  apiGroup: rbac.authorization.k8s.io
"@

    $tmpFile = Join-Path $env:TEMP ("rbac-" + $Namespace + "-" + [Guid]::NewGuid().ToString() + ".yaml")
    $yaml | Set-Content -Path $tmpFile -Encoding UTF8
    kubectl apply -f $tmpFile | Out-Null
    Remove-Item $tmpFile -Force -ErrorAction SilentlyContinue
}

Require-Command aws
Require-Command kubectl

if ($Agent1UserName.Length -ne 12 -or $Agent2UserName.Length -ne 12) {
    throw "Agent IAM usernames must be exactly 12 characters."
}

$accountId = aws sts get-caller-identity --query Account --output text
if (-not $accountId -or $LASTEXITCODE -ne 0) {
    throw "Unable to resolve AWS account ID. Run 'aws configure' first."
}

$clusterArn = "arn:aws:eks:${Region}:${accountId}:cluster/$ClusterName"

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host " SETUP AGENT WORKLOAD ACCESS" -ForegroundColor Cyan
Write-Host " Cluster : $ClusterName"
Write-Host " Region  : $Region"
Write-Host " Account : $accountId"
Write-Host "==============================================" -ForegroundColor Cyan

Write-Host "[1/4] Ensure IAM users..." -ForegroundColor Cyan
Ensure-IamUser -UserName $Agent1UserName
Ensure-IamUser -UserName $Agent2UserName

Write-Host "[2/4] Ensure IAM policy + attachments..." -ForegroundColor Cyan
$policyName = "ManagerMicroservicesEKSWorkloadAccess"
$policyDoc = @"
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowDescribeCluster",
      "Effect": "Allow",
      "Action": [
        "eks:DescribeCluster",
        "eks:ListClusters"
      ],
      "Resource": "*"
    },
    {
      "Sid": "AllowAccessKubernetesApi",
      "Effect": "Allow",
      "Action": [
        "eks:AccessKubernetesApi"
      ],
      "Resource": "$clusterArn"
    }
  ]
}
"@
$policyArn = Ensure-IamPolicy -PolicyName $policyName -PolicyDocumentJson $policyDoc
Ensure-UserPolicyAttachment -UserName $Agent1UserName -PolicyArn $policyArn
Ensure-UserPolicyAttachment -UserName $Agent2UserName -PolicyArn $policyArn

$changePasswordPolicyArn = "arn:aws:iam::aws:policy/IAMUserChangePassword"
Ensure-UserPolicyAttachment -UserName $Agent1UserName -PolicyArn $changePasswordPolicyArn
Ensure-UserPolicyAttachment -UserName $Agent2UserName -PolicyArn $changePasswordPolicyArn

Write-Host "[3/4] Ensure EKS access entries..." -ForegroundColor Cyan
$agent1Arn = "arn:aws:iam::${accountId}:user/$Agent1UserName"
$agent2Arn = "arn:aws:iam::${accountId}:user/$Agent2UserName"
Ensure-EksAccessEntry -ClusterName $ClusterName -Region $Region -PrincipalArn $agent1Arn -KubernetesGroup "agent1-ops"
Ensure-EksAccessEntry -ClusterName $ClusterName -Region $Region -PrincipalArn $agent2Arn -KubernetesGroup "agent2-ops"

Write-Host "[4/4] Apply namespace RBAC..." -ForegroundColor Cyan
Apply-NamespaceRbac -Namespace "agent1" -GroupName "agent1-ops" -RoleName "agent1-namespace-admin" -BindingName "agent1-ops-binding"
Apply-NamespaceRbac -Namespace "agent2" -GroupName "agent2-ops" -RoleName "agent2-namespace-admin" -BindingName "agent2-ops-binding"

Write-Host ""
Write-Host "============== ACCESS SUMMARY ==============" -ForegroundColor Green
Write-Host "Agent1 IAM user: $Agent1UserName -> group agent1-ops -> namespace agent1"
Write-Host "Agent2 IAM user: $Agent2UserName -> group agent2-ops -> namespace agent2"
Write-Host "Policy ARN      : $policyArn"
Write-Host "===========================================" -ForegroundColor Green

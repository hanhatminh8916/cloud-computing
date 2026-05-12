$ErrorActionPreference='Continue'
$env:AWS_PAGER=''
$region='us-east-1'
$vpcs=@('vpc-027722ecd6969f17a','vpc-076b26254489df959')

foreach($vpc in $vpcs){
  Write-Output "===== CLEAN $vpc ====="

  Write-Output "-- VPC Endpoints --"
  $epsTxt = aws ec2 describe-vpc-endpoints --region $region --filters "Name=vpc-id,Values=$vpc" --query "VpcEndpoints[].VpcEndpointId" --output text 2>$null
  $eps = @($epsTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($ep in $eps){ aws ec2 delete-vpc-endpoints --region $region --vpc-endpoint-ids $ep | Out-Null; Write-Output "DELETED_VPCE=$ep" }

  Write-Output "-- NAT Gateways --"
  $natTxt = aws ec2 describe-nat-gateways --region $region --filter "Name=vpc-id,Values=$vpc" "Name=state,Values=pending,available,failed,deleting" --query "NatGateways[].NatGatewayId" --output text 2>$null
  $nats = @($natTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($nat in $nats){ aws ec2 delete-nat-gateway --region $region --nat-gateway-id $nat | Out-Null; Write-Output "DELETE_NAT_REQUESTED=$nat" }

  Write-Output "-- Internet Gateways --"
  $igwTxt = aws ec2 describe-internet-gateways --region $region --filters "Name=attachment.vpc-id,Values=$vpc" --query "InternetGateways[].InternetGatewayId" --output text 2>$null
  $igws = @($igwTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($igw in $igws){ aws ec2 detach-internet-gateway --region $region --internet-gateway-id $igw --vpc-id $vpc 2>$null | Out-Null; aws ec2 delete-internet-gateway --region $region --internet-gateway-id $igw 2>$null | Out-Null; Write-Output "DELETED_IGW=$igw" }

  Write-Output "-- Non-default Security Groups --"
  $sgTxt = aws ec2 describe-security-groups --region $region --filters "Name=vpc-id,Values=$vpc" --query "SecurityGroups[?GroupName!='default'].GroupId" --output text 2>$null
  $sgs = @($sgTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($sg in $sgs){ aws ec2 delete-security-group --region $region --group-id $sg 2>$null | Out-Null; Write-Output "DELETE_SG_ATTEMPT=$sg" }

  Write-Output "-- Non-main Route Tables --"
  $rtTxt = aws ec2 describe-route-tables --region $region --filters "Name=vpc-id,Values=$vpc" --query "RouteTables[?Associations[?Main!=`true`]].RouteTableId" --output text 2>$null
  $rts = @($rtTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($rt in $rts){ aws ec2 delete-route-table --region $region --route-table-id $rt 2>$null | Out-Null; Write-Output "DELETE_RT_ATTEMPT=$rt" }

  Write-Output "-- Non-default NACLs --"
  $aclTxt = aws ec2 describe-network-acls --region $region --filters "Name=vpc-id,Values=$vpc" --query "NetworkAcls[?IsDefault==`false`].NetworkAclId" --output text 2>$null
  $acls = @($aclTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($acl in $acls){ aws ec2 delete-network-acl --region $region --network-acl-id $acl 2>$null | Out-Null; Write-Output "DELETE_NACL_ATTEMPT=$acl" }

  Write-Output "-- Subnets --"
  $subTxt = aws ec2 describe-subnets --region $region --filters "Name=vpc-id,Values=$vpc" --query "Subnets[].SubnetId" --output text 2>$null
  $subs = @($subTxt -split "\s+" | Where-Object { $_ -and $_ -ne 'None' })
  foreach($s in $subs){ aws ec2 delete-subnet --region $region --subnet-id $s 2>$null | Out-Null; Write-Output "DELETE_SUBNET_ATTEMPT=$s" }

  Write-Output "-- ENI remain check --"
  aws ec2 describe-network-interfaces --region $region --filters "Name=vpc-id,Values=$vpc" --query "NetworkInterfaces[].[NetworkInterfaceId,Status,InterfaceType,Description,RequesterManaged,Attachment.InstanceId]" --output table | Out-String

  Write-Output "-- SG remain check --"
  aws ec2 describe-security-groups --region $region --filters "Name=vpc-id,Values=$vpc" --query "SecurityGroups[].[GroupId,GroupName]" --output table | Out-String
}

$stacks=@('eksctl-microservices-cluster-v2-cluster','eksctl-microservices-cluster-cluster')
foreach($s in $stacks){
  aws cloudformation update-termination-protection --region $region --stack-name $s --no-enable-termination-protection 2>$null | Out-Null
  aws cloudformation delete-stack --region $region --stack-name $s 2>$null | Out-Null
  Write-Output "DELETE_STACK_REQUESTED=$s"
}

aws cloudformation list-stacks --region $region --stack-status-filter CREATE_COMPLETE UPDATE_COMPLETE UPDATE_ROLLBACK_COMPLETE ROLLBACK_COMPLETE DELETE_FAILED DELETE_IN_PROGRESS --query "StackSummaries[?contains(StackName,'microservices-cluster')].[StackName,StackStatus]" --output table | Out-String

Write-Output "EKS:"; aws eks list-clusters --region $region --query "clusters[?starts_with(@,'microservices-cluster')]" --output text
Write-Output "ECR:"; aws ecr describe-repositories --region $region --query "repositories[?starts_with(repositoryName,'agent1-') || starts_with(repositoryName,'agent2-') || starts_with(repositoryName,'manager-') || repositoryName=='ml-model-service'].repositoryName" --output text
Write-Output "RDS:"; aws rds describe-db-instances --region $region --query "DBInstances[?contains(DBInstanceIdentifier,'microservices')].[DBInstanceIdentifier,DBInstanceStatus]" --output text
Write-Output "EC2 tagged:"; aws ec2 describe-instances --region $region --filters Name=tag:alpha.eksctl.io/cluster-name,Values=microservices-cluster,microservices-cluster-v2 Name=instance-state-name,Values=pending,running,stopping,stopped --query "Reservations[].Instances[].InstanceId" --output text
Write-Output "NAT tagged:"; aws ec2 describe-nat-gateways --region $region --filter Name=tag:alpha.eksctl.io/cluster-name,Values=microservices-cluster,microservices-cluster-v2 Name=state,Values=pending,available --query "NatGateways[].NatGatewayId" --output text
Write-Output "EIP tagged:"; aws ec2 describe-addresses --region $region --filters Name=tag:alpha.eksctl.io/cluster-name,Values=microservices-cluster,microservices-cluster-v2 --query "Addresses[].AllocationId" --output text

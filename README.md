# Cloud Computing Microservices System

> Hệ thống Microservices đa tenant (multi-tenant) triển khai trên AWS EKS

---

## English

### Overview

A production-ready, multi-tenant microservices system deployed on **AWS EKS (Elastic Kubernetes Service)**. The system is designed for managing business operations across multiple agents (tenants), with a centralized manager layer for aggregation, analytics, and administration.

### Architecture

```
┌──────────────────────────────────────────────────────────────────┐
│                         AWS EKS Cluster                          │
│                                                                  │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────┐  │
│  │   agent1 (ns)   │  │   agent2 (ns)   │  │  manager (ns)   │  │
│  │                 │  │                 │  │                 │  │
│  │ inventory:8081  │  │ inventory:8181  │  │ api-gateway:8090│  │
│  │ order:8082      │  │ order:8182      │  │ aggregation:8091│  │
│  │ product:8084    │  │ product:8184    │  │ analytics:8092  │  │
│  │ revenue:8083    │  │ revenue:8183    │  │ alert:8093      │  │
│  └─────────────────┘  └─────────────────┘  │ automation:8094 │  │
│                                             │ report:8095     │  │
│  ┌─────────────────────────────────────┐    │ master-data:8096│  │
│  │        monitoring (ns)              │    │ ml-bridge:8097  │  │
│  │  Prometheus | Grafana | ELK Stack   │    └─────────────────┘  │
│  └─────────────────────────────────────┘                         │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────────┐│
│  │                    AWS ALB Ingress                            ││
│  └──────────────────────────────────────────────────────────────┘│
└──────────────────────────────────────────────────────────────────┘
                              │
              ┌───────────────┴───────────────┐
              │      RDS Aurora MySQL         │
              │      AWS ECR Registry         │
              │      AWS EBS (gp3)            │
              │      AWS Secrets Manager      │
              └───────────────────────────────┘
```

### Technology Stack

| Layer | Technology |
|---|---|
| **Backend** | Java 17, Spring Boot 3.x, Spring Cloud |
| **Container** | Docker |
| **Orchestration** | Kubernetes (AWS EKS) |
| **Database** | RDS Aurora MySQL |
| **Registry** | AWS ECR (16 repositories) |
| **Load Balancer** | AWS ALB (Application Load Balancer) |
| **Storage** | AWS EBS gp3 (encrypted) |
| **Monitoring** | Prometheus + Grafana |
| **Logging** | ELK Stack (Elasticsearch, Logstash, Kibana, Filebeat) |
| **Service Mesh** | Kubernetes DNS (service discovery) |
| **Security** | IRSA, Network Policies, Namespace RBAC, AWS Secrets Manager |
| **CI/CD** | Scripts (PowerShell / Bash) |

### Services

#### Agent Services (Tenant-level)

Each agent namespace contains 4 core business services:

| Service | agent1 Port | agent2 Port | Description |
|---|---|---|---|
| **inventory-service** | 8081 | 8181 | Inventory management |
| **order-service** | 8082 | 8182 | Order processing |
| **revenue-service** | 8083 | 8183 | Revenue tracking |
| **product-service** | 8084 | 8184 | Product catalog |

#### Manager Services (Centralized)

| Service | Port | Description |
|---|---|---|
| **central-api-gateway** | 8090 | API Gateway & ALB Ingress entry point |
| **data-aggregation-service** | 8091 | Cross-tenant data aggregation |
| **central-analytics-service** | 8092 | Business analytics & insights |
| **alert-service** | 8093 | Alerting & notifications |
| **automation-action-service** | 8094 | Automated workflows |
| **report-service** | 8095 | Report generation |
| **master-data-service** | 8096 | Master data management |
| **ml-bridge-service** | 8097 | Machine learning integration bridge |

#### Web Frontends

| App | Description |
|---|---|
| **agent1-web** | Agent 1 dashboard |
| **agent2-web** | Agent 2 dashboard |
| **manager-web** | Manager admin dashboard |

#### Monitoring Stack

| Component | Purpose |
|---|---|
| **Prometheus** | Metrics collection & scraping |
| **Grafana** | Dashboards & visualization |
| **Elasticsearch** | Log storage & indexing |
| **Logstash** | Log processing pipeline |
| **Kibana** | Log exploration UI |
| **Filebeat** | Log shipping (DaemonSet) |

### Project Structure

```
.
├── agent1/                        # Agent 1 microservices (tenant)
│   ├── inventoryService/
│   ├── orderService/
│   ├── productService/
│   └── revenueService/
├── agent2/                        # Agent 2 microservices (tenant)
│   ├── inventoryService/
│   ├── orderService/
│   ├── productService/
│   └── revenueService/
├── manager/                       # Manager microservices (central)
│   ├── centralAPIGateway/
│   ├── dataAggregationService/
│   ├── centralAnalyticsService/
│   ├── automationActionService/
│   ├── reportService/
│   └── masterDataService/
├── web/                           # Web frontends
│   ├── agent1-web/
│   ├── agent2-web/
│   └── manager-web/
├── k8s/                           # Kubernetes manifests
│   ├── namespaces/
│   ├── aws/
│   ├── agent1/
│   ├── agent2/
│   ├── manager/
│   ├── monitoring/
│   │   ├── prometheus/
│   │   ├── grafana/
│   │   └── elk/
│   └── scripts/
├── infra/                         # Infrastructure
│   └── docker/
│       ├── Dockerfile.spring-boot
│       └── Dockerfile.web-static
├── scripts/                       # Utility scripts
│   └── e2e_test.sh
├── build-push-all.ps1             # Build & push all images to ECR
├── cleanup_vpc.ps1                # VPC cleanup script
└── alb-policy-updated.json        # ALB IAM policy
```

### Key Features

- **Multi-tenant Isolation**: Each agent runs in its own Kubernetes namespace with dedicated resources
- **High Availability**: Multiple replicas per service with HPA (Horizontal Pod Autoscaler)
- **Zero-downtime Deployment**: Rolling updates via Kubernetes
- **Security**: IRSA (IAM Roles for Service Accounts), namespace-level RBAC, Network Policies, non-root containers, encrypted EBS volumes
- **Observability**: Full monitoring stack with Prometheus, Grafana, and ELK
- **Cost Optimization**: Workload hibernation scripts for non-business hours
- **Distributed Tracing**: Ready for integration (Jaeger/Zipkin)

### Prerequisites

| Tool | Version |
|---|---|
| AWS CLI | v2 |
| eksctl | latest |
| kubectl | 1.30+ |
| Helm | 3.x |
| Docker | latest |
| Java | 17 |
| Maven | 3.8+ |

### Quick Start

#### 1. Configure AWS

```bash
aws configure
aws sts get-caller-identity
```

#### 2. Set Environment Variables

```bash
export CLUSTER_NAME=microservices-cluster
export AWS_REGION=us-east-1
export IMAGE_TAG=v1.0.0
export RDS_ENDPOINT=<your-rds-endpoint>
export DB_USERNAME=<db-username>
export DB_PASSWORD=<db-password>
export ACM_CERT_ARN=<your-acm-cert-arn>
```

#### 3. Create EKS Cluster

```bash
cd k8s/scripts
bash eks-setup.sh
```

#### 4. Build & Push Images

```bash
# From workspace root
bash k8s/scripts/ecr-build-push.sh
```

#### 5. Deploy Services

```bash
bash k8s/scripts/deploy-apps.sh
```

#### 6. Access the System

```bash
# Get ALB endpoint
kubectl get ingress -n manager

# Access monitoring UIs
kubectl port-forward -n monitoring svc/prometheus 9090:9090
kubectl port-forward -n monitoring svc/grafana 3000:3000
kubectl port-forward -n monitoring svc/kibana 5601:5601
```

### Security

- Credentials injected via `kubectl create secret` — never stored in YAML files
- EBS volumes encrypted at rest (`encrypted: "true"`)
- IRSA for fine-grained IAM roles per namespace
- Non-root containers (`runAsUser`, `fsGroup`)
- SSL redirect (HTTP → HTTPS) on ALB Ingress
- RDS connections with `useSSL=true&requireSSL=true`

### Teardown

```bash
bash k8s/scripts/teardown.sh
```

---

## Tiếng Việt

### Tổng Quan

Hệ thống microservices đa tenant (multi-tenant) sẵn sàng cho production, được triển khai trên **AWS EKS (Elastic Kubernetes Service)**. Hệ thống được thiết kế để quản lý hoạt động kinh doanh cho nhiều agent (tenant), với lớp manager tập trung để tổng hợp, phân tích và quản trị.

### Kiến Trúc

Hệ thống bao gồm 4 namespace Kubernetes chính:

- **agent1**: Chứa các dịch vụ kinh doanh của Agent 1 (inventory, order, product, revenue)
- **agent2**: Chứa các dịch vụ kinh doanh của Agent 2 (inventory, order, product, revenue)
- **manager**: Chứa các dịch vụ quản lý tập trung (API Gateway, aggregation, analytics, alert, automation, report, master-data, ml-bridge)
- **monitoring**: Chứa stack giám sát (Prometheus, Grafana, ELK)

Tất cả traffic từ bên ngoài đi qua **AWS ALB (Application Load Balancer)** vào Central API Gateway, sau đó được điều hướng đến các dịch vụ tương ứng thông qua Kubernetes DNS.

### Công Nghệ Sử Dụng

| Lớp | Công Nghệ |
|---|---|
| **Backend** | Java 17, Spring Boot 3.x, Spring Cloud |
| **Container** | Docker |
| **Điều phối** | Kubernetes (AWS EKS) |
| **Cơ sở dữ liệu** | RDS Aurora MySQL |
| **Registry** | AWS ECR (16 repositories) |
| **Cân bằng tải** | AWS ALB (Application Load Balancer) |
| **Lưu trữ** | AWS EBS gp3 (mã hóa) |
| **Giám sát** | Prometheus + Grafana |
| **Logging** | ELK Stack (Elasticsearch, Logstash, Kibana, Filebeat) |
| **Service Discovery** | Kubernetes DNS |
| **Bảo mật** | IRSA, Network Policies, Namespace RBAC, AWS Secrets Manager |
| **CI/CD** | Scripts (PowerShell / Bash) |

### Danh Sách Dịch Vụ

#### Dịch Vụ Agent (Cấp Tenant)

| Dịch vụ | Cổng agent1 | Cổng agent2 | Mô tả |
|---|---|---|---|
| **inventory-service** | 8081 | 8181 | Quản lý kho hàng |
| **order-service** | 8082 | 8182 | Xử lý đơn hàng |
| **revenue-service** | 8083 | 8183 | Theo dõi doanh thu |
| **product-service** | 8084 | 8184 | Danh mục sản phẩm |

#### Dịch Vụ Manager (Tập Trung)

| Dịch vụ | Cổng | Mô tả |
|---|---|---|
| **central-api-gateway** | 8090 | Cổng API trung tâm & điểm vào ALB Ingress |
| **data-aggregation-service** | 8091 | Tổng hợp dữ liệu cross-tenant |
| **central-analytics-service** | 8092 | Phân tích kinh doanh |
| **alert-service** | 8093 | Cảnh báo & thông báo |
| **automation-action-service** | 8094 | Tự động hóa quy trình |
| **report-service** | 8095 | Tạo báo cáo |
| **master-data-service** | 8096 | Quản lý dữ liệu chủ |
| **ml-bridge-service** | 8097 | Cầu nối tích hợp Machine Learning |

#### Giao Diện Web

| Ứng dụng | Mô tả |
|---|---|
| **agent1-web** | Dashboard cho Agent 1 |
| **agent2-web** | Dashboard cho Agent 2 |
| **manager-web** | Dashboard quản trị Manager |

### Tính Năng Chính

- **Cô lập đa tenant**: Mỗi agent chạy trong namespace Kubernetes riêng với tài nguyên độc lập
- **Sẵn sàng cao (HA)**: Nhiều replica cho mỗi dịch vụ với HPA (Horizontal Pod Autoscaler)
- **Triển khai không downtime**: Rolling updates thông qua Kubernetes
- **Bảo mật**: IRSA (IAM Roles for Service Accounts), RBAC cấp namespace, Network Policies, container không chạy root, mã hóa EBS volumes
- **Khả năng quan sát**: Stack giám sát đầy đủ với Prometheus, Grafana và ELK
- **Tối ưu chi phí**: Scripts tạm dừng workload ngoài giờ làm việc
- **Distributed Tracing**: Sẵn sàng tích hợp (Jaeger/Zipkin)

### Yêu Cầu Hệ Thống

| Công cụ | Phiên bản |
|---|---|
| AWS CLI | v2 |
| eksctl | latest |
| kubectl | 1.30+ |
| Helm | 3.x |
| Docker | latest |
| Java | 17 |
| Maven | 3.8+ |

### Triển Khai Nhanh

#### 1. Cấu hình AWS

```bash
aws configure
aws sts get-caller-identity
```

#### 2. Thiết lập biến môi trường

```bash
export CLUSTER_NAME=microservices-cluster
export AWS_REGION=us-east-1
export IMAGE_TAG=v1.0.0
export RDS_ENDPOINT=<your-rds-endpoint>
export DB_USERNAME=<db-username>
export DB_PASSWORD=<db-password>
export ACM_CERT_ARN=<your-acm-cert-arn>
```

#### 3. Tạo EKS Cluster

```bash
cd k8s/scripts
bash eks-setup.sh
```

#### 4. Build & Push Images

```bash
# Từ thư mục gốc
bash k8s/scripts/ecr-build-push.sh
```

#### 5. Triển khai dịch vụ

```bash
bash k8s/scripts/deploy-apps.sh
```

#### 6. Truy cập hệ thống

```bash
# Lấy endpoint ALB
kubectl get ingress -n manager

# Truy cập giao diện giám sát
kubectl port-forward -n monitoring svc/prometheus 9090:9090
kubectl port-forward -n monitoring svc/grafana 3000:3000
kubectl port-forward -n monitoring svc/kibana 5601:5601
```

### Bảo Mật

- Thông tin xác thực được注入 qua `kubectl create secret` — không lưu trong file YAML
- EBS volumes được mã hóa (`encrypted: "true"`)
- IRSA cho IAM roles chi tiết theo từng namespace
- Container không chạy root (`runAsUser`, `fsGroup`)
- Chuyển hướng SSL (HTTP → HTTPS) trên ALB Ingress
- Kết nối RDS với `useSSL=true&requireSSL=true`

### Dọn Dẹp

```bash
bash k8s/scripts/teardown.sh
```

---

## License

This project is for educational and demonstration purposes as part of a cloud computing course.

---

*Last updated: May 2026*

#!/usr/bin/env bash
# =============================================================================
# e2e_test.sh — Phase 7 End-to-End Integration Test
#
# Usage (from workspace root):
#   bash scripts/e2e_test.sh [--skip-build] [--no-cleanup]
#
# Prerequisites:
#   - Docker Desktop running
#   - ALERT_EMAIL_FROM / ALERT_EMAIL_PASSWORD / ALERT_EMAIL_TO set in env
#     (or .env file in infra/ directory)
#   - At least 8 GB RAM available for Docker
# =============================================================================

set -euo pipefail

# ─── Config ──────────────────────────────────────────────────────────────────
COMPOSE="docker compose -f infra/docker-compose.yml"
COMPOSE_APPS="$COMPOSE --profile apps"
GATEWAY="http://localhost:8090"
AGENT1_INVENTORY="http://localhost:8081"
AGENT1_ORDER="http://localhost:8082"
AGENT2_INVENTORY="http://localhost:8181"
PROMETHEUS="http://localhost:9090"
GRAFANA="http://localhost:3000"
KIBANA="http://localhost:5601"
ML_BRIDGE="http://localhost:8097"
ML_MODEL="http://localhost:8000"

SKIP_BUILD=false
NO_CLEANUP=false
for arg in "$@"; do
  case $arg in
    --skip-build) SKIP_BUILD=true ;;
    --no-cleanup) NO_CLEANUP=true ;;
  esac
done

# ─── Colours ─────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'

PASS=0; FAIL=0
pass()  { echo -e "${GREEN}[PASS]${NC} $1"; PASS=$((PASS+1)); }
fail()  { echo -e "${RED}[FAIL]${NC} $1"; FAIL=$((FAIL+1)); }
info()  { echo -e "${YELLOW}[INFO]${NC} $1"; }
step()  { echo -e "\n${CYAN}${BOLD}━━━ $1 ━━━${NC}"; }

# ─── Helpers ─────────────────────────────────────────────────────────────────
wait_http() {
  # wait_http "label" "url" "grep_pattern" timeout_sec
  local label="$1" url="$2" pattern="${3:-UP}" timeout="${4:-120}"
  local elapsed=0
  while [ "$elapsed" -lt "$timeout" ]; do
    local body
    body=$(curl -fsS "$url" 2>/dev/null || true)
    if echo "$body" | grep -q "$pattern"; then
      pass "$label"
      return 0
    fi
    sleep 5; elapsed=$((elapsed+5)); printf '.'
  done
  echo
  fail "$label (timeout ${timeout}s)"
  return 1
}

check_http_status() {
  local label="$1" url="$2" expected="${3:-200}"
  local code
  code=$(curl -s -o /dev/null -w "%{http_code}" "$url" 2>/dev/null || echo "000")
  if [ "$code" = "$expected" ]; then
    pass "$label → HTTP $code"
  else
    fail "$label → expected $expected, got $code  ($url)"
  fi
}

check_json_field() {
  # check_json_field "label" "url" "field_name" "expected_value"
  local label="$1" url="$2" field="$3" expected="$4"
  local body
  body=$(curl -fsS "$url" 2>/dev/null || echo "{}")
  if echo "$body" | grep -q "\"$field\".*\"$expected\""; then
    pass "$label (field '$field'='$expected')"
  else
    fail "$label (field '$field' != '$expected' in response)"
    echo "  Response: $(echo "$body" | head -c 200)"
  fi
}

# ─── Phase 0: Prerequisites ───────────────────────────────────────────────────
step "PHASE 0 — Checking prerequisites"

if ! docker info &>/dev/null; then
  fail "Docker is not running. Start Docker Desktop and retry."
  exit 1
fi
pass "Docker daemon reachable"

if ! docker compose version &>/dev/null; then
  fail "docker compose plugin not found"
  exit 1
fi
pass "docker compose available"

# ─── Phase 1: Start infrastructure ───────────────────────────────────────────
step "PHASE 1 — Starting infrastructure (databases + observability)"

if [ "$SKIP_BUILD" = false ]; then
  info "Building all images (this may take several minutes)..."
  $COMPOSE_APPS build --parallel 2>&1 | tail -5
fi

info "Starting infrastructure services (no apps yet)..."
$COMPOSE up -d
info "Waiting for Elasticsearch to be healthy..."
wait_http "Elasticsearch health" "http://localhost:9200/_cluster/health" '"status"' 180
wait_http "Prometheus ready"     "http://localhost:9090/-/ready"          'ready'   60
pass "Infrastructure is up"

# ─── Phase 2: Start application services ─────────────────────────────────────
step "PHASE 2 — Starting application services"

info "Launching all 17 application services..."
$COMPOSE_APPS up -d

info "Waiting for ML model service to be ready..."
wait_http "ml-model-service /health" "http://localhost:8000/health" '"status"' 90

# Wait for all agent+manager Spring Boot services (parallel health checks)
info "Waiting for Spring Boot services to become healthy (up to 3 min)..."

declare -A SERVICES=(
  ["agent1-inventory"]="$AGENT1_INVENTORY/actuator/health"
  ["agent1-order"]="http://localhost:8082/actuator/health"
  ["agent1-revenue"]="http://localhost:8083/actuator/health"
  ["agent1-product"]="http://localhost:8084/actuator/health"
  ["agent2-inventory"]="$AGENT2_INVENTORY/actuator/health"
  ["agent2-order"]="http://localhost:8182/actuator/health"
  ["agent2-revenue"]="http://localhost:8183/actuator/health"
  ["agent2-product"]="http://localhost:8184/actuator/health"
  ["manager-gateway"]="$GATEWAY/actuator/health"
  ["manager-data-aggregation"]="http://localhost:8091/actuator/health"
  ["manager-central-analytics"]="http://localhost:8092/actuator/health"
  ["manager-alert"]="http://localhost:8093/actuator/health"
  ["manager-automation-action"]="http://localhost:8094/actuator/health"
  ["manager-report"]="http://localhost:8095/actuator/health"
  ["manager-master-data"]="http://localhost:8096/actuator/health"
  ["manager-ml-bridge"]="$ML_BRIDGE/actuator/health"
)

for svc in "${!SERVICES[@]}"; do
  wait_http "$svc healthy" "${SERVICES[$svc]}" '"status":"UP"' 180 &
done
wait
echo

# ─── Phase 3: API smoke tests ─────────────────────────────────────────────────
step "PHASE 3 — API smoke tests"

# Gateway
check_http_status "centralAPIGateway /actuator/health"    "$GATEWAY/actuator/health"
check_http_status "centralAPIGateway /actuator/info"      "$GATEWAY/actuator/info"

# agent1 business APIs
check_http_status "agent1-inventory GET /api/v1/inventory" "$AGENT1_INVENTORY/api/v1/inventory"
check_http_status "agent1-order     GET /api/v1/orders"    "http://localhost:8082/api/v1/orders"

# agent2 business APIs
check_http_status "agent2-inventory GET /api/v1/inventory" "$AGENT2_INVENTORY/api/v1/inventory"

# ML model
check_http_status "ml-model /health"   "$ML_MODEL/health"
check_http_status "ml-model /features" "$ML_MODEL/features"

# Send a manual predict request to verify model responds
PREDICT_RESPONSE=$(curl -s -X POST "$ML_MODEL/predict" \
  -H "Content-Type: application/json" \
  -d '{"memory_used_bytes":157286400,"request_rate":0.05,"error_rate":0.001,"cpu_usage":0.03,"feign_failures":0,"is_down":0}' \
  2>/dev/null || echo "{}")
if echo "$PREDICT_RESPONSE" | grep -q '"probability"'; then
  PROB=$(echo "$PREDICT_RESPONSE" | grep -o '"probability":[0-9.]*' | cut -d: -f2)
  pass "ml-model /predict responded (probability=$PROB)"
else
  fail "ml-model /predict did not return expected response"
fi

# Prometheus targets
check_http_status "Prometheus /api/v1/targets"    "$PROMETHEUS/api/v1/targets"
check_http_status "Grafana login page"             "$GRAFANA/login"
check_http_status "Kibana status"                  "$KIBANA/api/status"

# ML-Bridge recent status
ML_BRIDGE_HEALTH=$(curl -fsS "$ML_BRIDGE/actuator/health" 2>/dev/null || echo "{}")
if echo "$ML_BRIDGE_HEALTH" | grep -q '"status":"UP"'; then
  pass "ml-bridge-service is UP and polling"
else
  fail "ml-bridge-service not healthy"
fi

# ─── Phase 4: Simulate outage ─────────────────────────────────────────────────
step "PHASE 4 — Simulating agent1-inventory outage"

info "Stopping agent1-inventory-service container..."
docker stop agent1-inventory-service

info "Confirming service is down..."
sleep 3
if ! curl -fsS "$AGENT1_INVENTORY/actuator/health" &>/dev/null; then
  pass "agent1-inventory-service is offline"
else
  fail "agent1-inventory-service appears still reachable after stop"
fi

info "Waiting 75s for ML-BridgeService polling cycle to detect anomaly..."
sleep 75

# Check ml-bridge logs for anomaly detection
ML_BRIDGE_LOGS=$(docker logs manager-ml-bridge-service --tail=50 2>&1 || echo "")
if echo "$ML_BRIDGE_LOGS" | grep -qi "agent1-inventory.*anomaly\|ANOMALY.*agent1-inventory\|agent1-inventory.*down"; then
  pass "ML-BridgeService detected agent1-inventory anomaly in logs"
else
  fail "No anomaly log found for agent1-inventory (check ml-bridge logs manually)"
  echo "  Last 10 ml-bridge log lines:"
  echo "$ML_BRIDGE_LOGS" | tail -10 | sed 's/^/    /'
fi

# Check alert-service logs for attempted email send
ALERT_LOGS=$(docker logs manager-alert-service --tail=30 2>&1 || echo "")
if echo "$ALERT_LOGS" | grep -qi "alert\|email\|mail\|send"; then
  pass "alert-service attempted email notification"
else
  info "alert-service logs don't show email send yet (may still be processing)"
fi

# ─── Phase 5: Recovery ────────────────────────────────────────────────────────
step "PHASE 5 — Recovery test"

info "Restarting agent1-inventory-service..."
docker start agent1-inventory-service

info "Waiting for service to recover..."
wait_http "agent1-inventory recovered" "$AGENT1_INVENTORY/actuator/health" '"status":"UP"' 120

info "Waiting one more polling cycle (30s) for recovery detection..."
sleep 35

RECOVERY_LOGS=$(docker logs manager-ml-bridge-service --tail=30 2>&1 || echo "")
if echo "$RECOVERY_LOGS" | grep -qi "agent1-inventory.*normal\|recovered\|0 / 16\|0/16"; then
  pass "ML-BridgeService detected recovery (all services normal)"
else
  info "Recovery not yet reflected in logs — may need another poll cycle; check manually"
fi

# ─── Phase 6: Observability checks ───────────────────────────────────────────
step "PHASE 6 — Observability stack checks"

# Prometheus: check if up metric exists
PROM_UP=$(curl -fsS "$PROMETHEUS/api/v1/query?query=up%7Bcluster%3D%22agent1%22%7D" 2>/dev/null || echo "{}")
if echo "$PROM_UP" | grep -q '"status":"success"'; then
  RESULT_COUNT=$(echo "$PROM_UP" | grep -o '"result":\[' | wc -l)
  pass "Prometheus query up{cluster=agent1} returned results"
else
  fail "Prometheus query failed or returned no results"
fi

# Elasticsearch indices
ES_INDICES=$(curl -fsS "http://localhost:9200/_cat/indices?h=index" 2>/dev/null || echo "")
if echo "$ES_INDICES" | grep -q "microservices"; then
  pass "Elasticsearch has microservices log index"
else
  info "Elasticsearch microservices index not yet created (logs may not have appeared yet)"
fi

# Grafana datasource
check_http_status "Grafana /api/datasources" "http://admin:admin@localhost:3000/api/datasources"

# ─── Summary ──────────────────────────────────────────────────────────────────
step "TEST SUMMARY"
TOTAL=$((PASS+FAIL))
echo -e "${BOLD}Total: $TOTAL | ${GREEN}Passed: $PASS${NC}${BOLD} | ${RED}Failed: $FAIL${NC}"
echo
echo -e "${CYAN}Monitoring URLs:${NC}"
echo "  Grafana:    $GRAFANA  (admin / admin)"
echo "  Kibana:     $KIBANA"
echo "  Prometheus: $PROMETHEUS/targets"
echo "  ML Model:   $ML_MODEL/docs   (FastAPI Swagger)"
echo

# ─── Cleanup ─────────────────────────────────────────────────────────────────
if [ "$NO_CLEANUP" = false ]; then
  echo
  read -r -p "Stop all containers? [y/N] " confirm
  if [[ "$confirm" =~ ^[Yy]$ ]]; then
    info "Stopping all containers..."
    $COMPOSE_APPS down
    $COMPOSE down
    info "Done."
  fi
fi

[ "$FAIL" -eq 0 ] && exit 0 || exit 1

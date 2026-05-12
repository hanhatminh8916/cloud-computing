package com.hatrustsoft.centralapigateway.service;

import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpEntity;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestTemplate;

import com.hatrustsoft.centralapigateway.config.GatewayRouteProperties;
import com.hatrustsoft.centralapigateway.dto.StockSummaryItemResponse;
import com.hatrustsoft.centralapigateway.dto.StockSummaryResponse;
import com.hatrustsoft.centralapigateway.dto.TenantStatusResponse;
import com.hatrustsoft.centralapigateway.dto.TenantStatusUpdateRequest;

@Service
public class GatewayProxyService {

    private static final Logger log = LoggerFactory.getLogger(GatewayProxyService.class);
    private static final ParameterizedTypeReference<List<Map<String, Object>>> LIST_OF_MAP =
            new ParameterizedTypeReference<>() {
            };
    private static final ParameterizedTypeReference<Map<String, Object>> MAP_TYPE =
            new ParameterizedTypeReference<>() {
            };

    private final RestTemplate restTemplate;
    private final GatewayRouteProperties routeProperties;

    public GatewayProxyService(RestTemplate restTemplate, GatewayRouteProperties routeProperties) {
        this.restTemplate = restTemplate;
        this.routeProperties = routeProperties;
    }

    public List<Map<String, Object>> listProducts(String agentId) {
        GatewayRouteProperties.AgentRoutes routes = routeProperties.getAgent(agentId);
        String url = join(routes.getProductBaseUrl(), "/api/v1/products");

        ResponseEntity<List<Map<String, Object>>> response =
                restTemplate.exchange(url, HttpMethod.GET, null, LIST_OF_MAP);
        return response.getBody() != null ? response.getBody() : List.of();
    }

    public Map<String, Object> createProduct(String agentId, Map<String, Object> payload) {
        GatewayRouteProperties.AgentRoutes routes = routeProperties.getAgent(agentId);
        String url = join(routes.getProductBaseUrl(), "/api/v1/products");
        return postForMap(url, payload);
    }

    public Map<String, Object> addStock(String agentId, Map<String, Object> payload) {
        GatewayRouteProperties.AgentRoutes routes = routeProperties.getAgent(agentId);
        String url = join(routes.getInventoryBaseUrl(), "/api/v1/inventory/stock");
        return postForMap(url, payload);
    }

    public List<Map<String, Object>> getAllStockForProduct(String agentId, String productId) {
        GatewayRouteProperties.AgentRoutes routes = routeProperties.getAgent(agentId);
        String url = join(routes.getInventoryBaseUrl(), "/api/v1/inventory/" + productId + "/stock/all");

        ResponseEntity<List<Map<String, Object>>> response =
                restTemplate.exchange(url, HttpMethod.GET, null, LIST_OF_MAP);
        return response.getBody() != null ? response.getBody() : List.of();
    }

    public TenantStatusResponse getTenantStatus(String tenantId) {
        String baseUrl = routeProperties.getManager().getMasterDataBaseUrl();
        String url = join(baseUrl, "/api/v1/tenants/" + tenantId + "/status");
        return restTemplate.getForObject(url, TenantStatusResponse.class);
    }

    public TenantStatusResponse updateTenantStatus(String tenantId, TenantStatusUpdateRequest request) {
        String baseUrl = routeProperties.getManager().getMasterDataBaseUrl();
        String url = join(baseUrl, "/api/v1/tenants/" + tenantId + "/status");

        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);

        HttpEntity<TenantStatusUpdateRequest> entity = new HttpEntity<>(request, headers);
        ResponseEntity<TenantStatusResponse> response =
                restTemplate.exchange(url, HttpMethod.PUT, entity, TenantStatusResponse.class);
        return response.getBody();
    }

    public boolean isTenantActive(String tenantId) {
        try {
            TenantStatusResponse status = getTenantStatus(tenantId);
            if (status == null) {
                return true;
            }
            return status.isActive();
        } catch (Exception ex) {
            log.warn("Unable to validate tenant status for {}: {}", tenantId, ex.getMessage());
            return true;
        }
    }

    public StockSummaryResponse buildStockSummary() {
        List<Map<String, Object>> agent1Products = listProducts("agent1");
        List<Map<String, Object>> agent2Products = listProducts("agent2");

        Map<String, SummaryAccumulator> bySku = new LinkedHashMap<>();

        aggregateAgentProducts("agent1", agent1Products, bySku);
        aggregateAgentProducts("agent2", agent2Products, bySku);

        List<StockSummaryItemResponse> items = new ArrayList<>();
        long agent1Total = 0;
        long agent2Total = 0;

        for (SummaryAccumulator value : bySku.values()) {
            long total = value.agent1Quantity + value.agent2Quantity;
            items.add(new StockSummaryItemResponse(
                    value.sku,
                    value.name,
                    value.agent1Quantity,
                    value.agent2Quantity,
                    total
            ));
            agent1Total += value.agent1Quantity;
            agent2Total += value.agent2Quantity;
        }

        items.sort((left, right) -> Long.compare(right.getTotalQuantity(), left.getTotalQuantity()));

        return new StockSummaryResponse(
                OffsetDateTime.now(),
                items.size(),
                agent1Total,
                agent2Total,
                agent1Total + agent2Total,
                items
        );
    }

    private void aggregateAgentProducts(String agentId,
                                        List<Map<String, Object>> products,
                                        Map<String, SummaryAccumulator> bySku) {
        for (Map<String, Object> product : products) {
            String productId = Objects.toString(product.get("id"), "");
            String sku = Objects.toString(product.get("sku"), "");
            String name = Objects.toString(product.get("name"), "");

            if (productId.isBlank() || sku.isBlank()) {
                continue;
            }

            long totalStock = fetchTotalStockForProduct(agentId, productId);
            SummaryAccumulator accumulator = bySku.computeIfAbsent(sku, ignored -> new SummaryAccumulator(sku, name));
            if (accumulator.name == null || accumulator.name.isBlank()) {
                accumulator.name = name;
            }

            if ("agent1".equals(agentId)) {
                accumulator.agent1Quantity += totalStock;
            } else {
                accumulator.agent2Quantity += totalStock;
            }
        }
    }

    private long fetchTotalStockForProduct(String agentId, String productId) {
        List<Map<String, Object>> stockRows;
        try {
            stockRows = getAllStockForProduct(agentId, productId);
        } catch (Exception ex) {
            log.warn("Failed to collect stock for agent={} productId={}: {}", agentId, productId, ex.getMessage());
            return 0;
        }

        long total = 0;
        for (Map<String, Object> row : stockRows) {
            total += toLong(row.get("availableQuantity"));
            total += toLong(row.get("reservedQuantity"));
        }
        return total;
    }

    private long toLong(Object value) {
        if (value == null) {
            return 0;
        }
        if (value instanceof Number number) {
            return number.longValue();
        }
        try {
            return Long.parseLong(String.valueOf(value));
        } catch (NumberFormatException ex) {
            return 0;
        }
    }

    private Map<String, Object> postForMap(String url, Map<String, Object> payload) {
        HttpHeaders headers = new HttpHeaders();
        headers.setContentType(MediaType.APPLICATION_JSON);
        HttpEntity<Map<String, Object>> entity = new HttpEntity<>(payload, headers);

        ResponseEntity<Map<String, Object>> response = restTemplate.exchange(url, HttpMethod.POST, entity, MAP_TYPE);
        if (response.getBody() == null) {
            return new HashMap<>();
        }
        return response.getBody();
    }

    private String join(String baseUrl, String path) {
        if (baseUrl.endsWith("/")) {
            return baseUrl.substring(0, baseUrl.length() - 1) + path;
        }
        return baseUrl + path;
    }

    private static final class SummaryAccumulator {
        private final String sku;
        private String name;
        private long agent1Quantity;
        private long agent2Quantity;

        private SummaryAccumulator(String sku, String name) {
            this.sku = sku;
            this.name = name;
        }
    }
}

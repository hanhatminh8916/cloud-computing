package com.hatrustsoft.centralapigateway.controller;

import java.util.List;
import java.util.Map;
import java.util.Base64;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.server.ResponseStatusException;

import com.hatrustsoft.centralapigateway.config.GatewayRouteProperties;
import com.hatrustsoft.centralapigateway.dto.StockSummaryResponse;
import com.hatrustsoft.centralapigateway.dto.TenantStatusResponse;
import com.hatrustsoft.centralapigateway.dto.TenantStatusUpdateRequest;
import com.hatrustsoft.centralapigateway.service.GatewayProxyService;

import jakarta.validation.Valid;

@RestController
@RequestMapping("/api")
public class GatewayApiController {

    private final GatewayProxyService gatewayProxyService;
    private final GatewayRouteProperties routeProperties;

    @Value("${security.sso.enabled:false}")
    private boolean ssoEnabled;

    @Value("${security.sso.cognito.region:us-east-1}")
    private String cognitoRegion;

    @Value("${security.sso.cognito.user-pool-id:}")
    private String cognitoUserPoolId;

    @Value("${security.sso.cognito.client-id:}")
    private String cognitoClientId;

    @Value("${security.sso.cognito.client-secret:}")
    private String cognitoClientSecret;

    private final ObjectMapper objectMapper = new ObjectMapper();

    public GatewayApiController(GatewayProxyService gatewayProxyService,
                                GatewayRouteProperties routeProperties) {
        this.gatewayProxyService = gatewayProxyService;
        this.routeProperties = routeProperties;
    }

    @GetMapping("/auth/config")
    public Map<String, Object> authConfig() {
        return Map.of(
                "ssoEnabled", ssoEnabled,
                "region", cognitoRegion,
                "userPoolId", cognitoUserPoolId == null ? "" : cognitoUserPoolId,
                "clientId", cognitoClientId == null ? "" : cognitoClientId,
                "hasClientSecret", cognitoClientSecret != null && !cognitoClientSecret.isBlank()
        );
    }

    @PostMapping("/auth/login")
    public ResponseEntity<Map<String, Object>> login(@RequestBody Map<String, String> request) {
        try {
            String username = safe(request.get("username"));
            String password = safe(request.get("password"));

            if (username.isBlank() || password.isBlank()) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "username/password is required");
            }

            Map<String, Object> authParameters = new java.util.LinkedHashMap<>();
            authParameters.put("USERNAME", username);
            authParameters.put("PASSWORD", password);
            addSecretHash(authParameters, username);

            Map<String, Object> payload = Map.of(
                    "AuthFlow", "USER_PASSWORD_AUTH",
                    "ClientId", safe(cognitoClientId),
                    "AuthParameters", authParameters
            );

            Map<String, Object> cognito = invokeCognitoInitiateAuth(payload);
            return ResponseEntity.ok(extractAuthResult(cognito, username));
        } catch (ResponseStatusException exception) {
            return authError(exception);
        } catch (Exception exception) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(Map.of("message", "Cannot process login request"));
        }
    }

    @PostMapping("/auth/refresh")
    public ResponseEntity<Map<String, Object>> refresh(@RequestBody Map<String, String> request) {
        try {
            String refreshToken = safe(request.get("refreshToken"));
            String username = safe(request.get("username"));

            if (refreshToken.isBlank()) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "refreshToken is required");
            }

            if (needsClientSecret() && username.isBlank()) {
                throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "username is required when client secret is enabled");
            }

            Map<String, Object> authParameters = new java.util.LinkedHashMap<>();
            authParameters.put("REFRESH_TOKEN", refreshToken);
            if (!username.isBlank()) {
                authParameters.put("USERNAME", username);
            }
            addSecretHash(authParameters, username);

            Map<String, Object> payload = Map.of(
                    "AuthFlow", "REFRESH_TOKEN_AUTH",
                    "ClientId", safe(cognitoClientId),
                    "AuthParameters", authParameters
            );

            Map<String, Object> cognito = invokeCognitoInitiateAuth(payload);
            return ResponseEntity.ok(extractAuthResult(cognito, username));
        } catch (ResponseStatusException exception) {
            return authError(exception);
        } catch (Exception exception) {
            return ResponseEntity.status(HttpStatus.BAD_GATEWAY).body(Map.of("message", "Cannot process refresh request"));
        }
    }

    private ResponseEntity<Map<String, Object>> authError(ResponseStatusException exception) {
        String message = safe(exception.getReason());
        if (message.isBlank()) {
            message = "Authentication failed";
        }
        return ResponseEntity.status(exception.getStatusCode()).body(Map.of("message", message));
    }

    private String safe(String value) {
        return value == null ? "" : value.trim();
    }

    private boolean needsClientSecret() {
        return cognitoClientSecret != null && !cognitoClientSecret.isBlank();
    }

    private void addSecretHash(Map<String, Object> authParameters, String username) {
        if (!needsClientSecret()) {
            return;
        }
        if (username == null || username.isBlank()) {
            return;
        }

        try {
            String data = username + safe(cognitoClientId);
            Mac mac = Mac.getInstance("HmacSHA256");
            SecretKeySpec secretKeySpec = new SecretKeySpec(cognitoClientSecret.getBytes(java.nio.charset.StandardCharsets.UTF_8), "HmacSHA256");
            mac.init(secretKeySpec);
            String hash = Base64.getEncoder().encodeToString(mac.doFinal(data.getBytes(java.nio.charset.StandardCharsets.UTF_8)));
            authParameters.put("SECRET_HASH", hash);
        } catch (Exception exception) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Cannot compute Cognito secret hash", exception);
        }
    }

    private Map<String, Object> invokeCognitoInitiateAuth(Map<String, Object> payload) {
        if (safe(cognitoClientId).isBlank() || safe(cognitoRegion).isBlank()) {
            throw new ResponseStatusException(HttpStatus.INTERNAL_SERVER_ERROR, "Cognito configuration is missing");
        }

        try {
            java.net.http.HttpRequest request = java.net.http.HttpRequest.newBuilder()
                    .uri(java.net.URI.create("https://cognito-idp." + cognitoRegion + ".amazonaws.com/"))
                    .header("Content-Type", "application/x-amz-json-1.1")
                    .header("X-Amz-Target", "AWSCognitoIdentityProviderService.InitiateAuth")
                    .POST(java.net.http.HttpRequest.BodyPublishers.ofString(objectMapper.writeValueAsString(payload)))
                    .build();

            java.net.http.HttpResponse<String> response = java.net.http.HttpClient.newHttpClient()
                    .send(request, java.net.http.HttpResponse.BodyHandlers.ofString());

            Map<String, Object> data = objectMapper.readValue(response.body(), new TypeReference<>() {});
            if (response.statusCode() >= 400 || data.containsKey("__type")) {
                String message = String.valueOf(data.getOrDefault("message", "Cognito authentication failed"));
                throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, message);
            }
            return data;
        } catch (ResponseStatusException exception) {
            throw exception;
        } catch (Exception exception) {
            throw new ResponseStatusException(HttpStatus.BAD_GATEWAY, "Cannot reach Cognito", exception);
        }
    }

    @SuppressWarnings("unchecked")
    private Map<String, Object> extractAuthResult(Map<String, Object> cognitoPayload, String username) {
        Object authResultRaw = cognitoPayload.get("AuthenticationResult");
        if (!(authResultRaw instanceof Map<?, ?> authResult)) {
            throw new ResponseStatusException(HttpStatus.UNAUTHORIZED, "Authentication result missing");
        }

        return Map.of(
                "accessToken", toStringValue(authResult.get("AccessToken")),
                "idToken", toStringValue(authResult.get("IdToken")),
                "refreshToken", toStringValue(authResult.get("RefreshToken")),
                "expiresIn", toLongValue(authResult.get("ExpiresIn"), 3600L),
                "username", username
        );
    }

    private String toStringValue(Object value) {
        return value == null ? "" : String.valueOf(value);
    }

    private long toLongValue(Object value, long fallback) {
        if (value == null) {
            return fallback;
        }
        if (value instanceof Number number) {
            return number.longValue();
        }
        try {
            return Long.parseLong(String.valueOf(value));
        } catch (NumberFormatException exception) {
            return fallback;
        }
    }

    @GetMapping("/{agentId}/products")
    public List<Map<String, Object>> listProducts(@PathVariable String agentId) {
        String normalized = routeProperties.normalizeAgent(agentId);
        return gatewayProxyService.listProducts(normalized);
    }

    @PostMapping("/{agentId}/products")
    public ResponseEntity<Map<String, Object>> createProduct(@PathVariable String agentId,
                                                             @RequestBody Map<String, Object> payload) {
        String normalized = routeProperties.normalizeAgent(agentId);
        Map<String, Object> response = gatewayProxyService.createProduct(normalized, payload);
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    @PostMapping("/{agentId}/inventory/stock")
    public ResponseEntity<Map<String, Object>> addStock(@PathVariable String agentId,
                                                        @RequestBody Map<String, Object> payload) {
        String normalized = routeProperties.normalizeAgent(agentId);
        Map<String, Object> response = gatewayProxyService.addStock(normalized, payload);
        return ResponseEntity.status(HttpStatus.CREATED).body(response);
    }

    @GetMapping("/{agentId}/inventory/{productId}/stock/all")
    public List<Map<String, Object>> getAllStockForProduct(@PathVariable String agentId,
                                                            @PathVariable String productId) {
        String normalized = routeProperties.normalizeAgent(agentId);
        return gatewayProxyService.getAllStockForProduct(normalized, productId);
    }

    @GetMapping("/{agentId}/tenant-status")
    public TenantStatusResponse getAgentTenantStatus(@PathVariable String agentId) {
        String normalized = routeProperties.normalizeAgent(agentId);
        return gatewayProxyService.getTenantStatus(normalized);
    }

    @GetMapping("/manager/stock-summary")
    public StockSummaryResponse stockSummary() {
        return gatewayProxyService.buildStockSummary();
    }

    @GetMapping("/manager/tenants/{tenantId}/status")
    public TenantStatusResponse tenantStatus(@PathVariable String tenantId) {
        return gatewayProxyService.getTenantStatus(tenantId);
    }

    @PutMapping("/manager/tenants/{tenantId}/status")
    public TenantStatusResponse updateTenantStatus(@PathVariable String tenantId,
                                                   @Valid @RequestBody TenantStatusUpdateRequest request) {
        return gatewayProxyService.updateTenantStatus(tenantId, request);
    }
}

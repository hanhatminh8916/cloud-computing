package com.hatrustsoft.centralapigateway.config;

import java.util.Locale;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.server.ResponseStatusException;

@Component
@ConfigurationProperties(prefix = "gateway.routes")
public class GatewayRouteProperties {

    private AgentRoutes agent1 = new AgentRoutes();
    private AgentRoutes agent2 = new AgentRoutes();
    private ManagerRoutes manager = new ManagerRoutes();

    public AgentRoutes getAgent1() {
        return agent1;
    }

    public void setAgent1(AgentRoutes agent1) {
        this.agent1 = agent1;
    }

    public AgentRoutes getAgent2() {
        return agent2;
    }

    public void setAgent2(AgentRoutes agent2) {
        this.agent2 = agent2;
    }

    public ManagerRoutes getManager() {
        return manager;
    }

    public void setManager(ManagerRoutes manager) {
        this.manager = manager;
    }

    public AgentRoutes getAgent(String agentId) {
        String normalized = normalizeAgent(agentId);
        if ("agent1".equals(normalized)) {
            return agent1;
        }
        return agent2;
    }

    public String normalizeAgent(String agentId) {
        String normalized = agentId == null ? "" : agentId.trim().toLowerCase(Locale.ROOT);
        if (!"agent1".equals(normalized) && !"agent2".equals(normalized)) {
            throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Unsupported agentId: " + agentId);
        }
        return normalized;
    }

    public static class AgentRoutes {
        private String productBaseUrl;
        private String inventoryBaseUrl;

        public String getProductBaseUrl() {
            return productBaseUrl;
        }

        public void setProductBaseUrl(String productBaseUrl) {
            this.productBaseUrl = productBaseUrl;
        }

        public String getInventoryBaseUrl() {
            return inventoryBaseUrl;
        }

        public void setInventoryBaseUrl(String inventoryBaseUrl) {
            this.inventoryBaseUrl = inventoryBaseUrl;
        }
    }

    public static class ManagerRoutes {
        private String masterDataBaseUrl;

        public String getMasterDataBaseUrl() {
            return masterDataBaseUrl;
        }

        public void setMasterDataBaseUrl(String masterDataBaseUrl) {
            this.masterDataBaseUrl = masterDataBaseUrl;
        }
    }
}

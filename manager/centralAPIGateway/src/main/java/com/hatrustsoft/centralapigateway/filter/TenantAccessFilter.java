package com.hatrustsoft.centralapigateway.filter;

import java.io.IOException;

import org.springframework.lang.NonNull;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import com.hatrustsoft.centralapigateway.service.GatewayProxyService;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;

@Component
public class TenantAccessFilter extends OncePerRequestFilter {

    private final GatewayProxyService gatewayProxyService;

    public TenantAccessFilter(GatewayProxyService gatewayProxyService) {
        this.gatewayProxyService = gatewayProxyService;
    }

    @Override
    protected boolean shouldNotFilter(@NonNull HttpServletRequest request) {
        String path = request.getRequestURI();
        return !(path.startsWith("/api/agent1") || path.startsWith("/api/agent2"));
    }

    @Override
    protected void doFilterInternal(@NonNull HttpServletRequest request,
                                    @NonNull HttpServletResponse response,
                                    @NonNull FilterChain filterChain)
            throws ServletException, IOException {

        String path = request.getRequestURI();
        String tenantId = path.startsWith("/api/agent1") ? "agent1" : "agent2";

        if (!gatewayProxyService.isTenantActive(tenantId)) {
            response.setStatus(HttpServletResponse.SC_FORBIDDEN);
            response.setContentType("application/json");
            response.getWriter().write("{\"message\":\"Tenant " + tenantId + " is disabled\"}");
            return;
        }

        filterChain.doFilter(request, response);
    }
}

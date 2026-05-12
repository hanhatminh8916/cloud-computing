package com.hatrustsoft.masterdataservice.controller;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import com.hatrustsoft.masterdataservice.dto.TenantStatusResponse;
import com.hatrustsoft.masterdataservice.dto.TenantStatusUpdateRequest;
import com.hatrustsoft.masterdataservice.service.TenantAccessService;

import jakarta.validation.Valid;

@RestController
@RequestMapping("/api/v1/tenants")
public class TenantAccessController {

    private final TenantAccessService tenantAccessService;

    public TenantAccessController(TenantAccessService tenantAccessService) {
        this.tenantAccessService = tenantAccessService;
    }

    @GetMapping("/{tenantId}/status")
    public TenantStatusResponse getStatus(@PathVariable String tenantId) {
        return tenantAccessService.getStatus(tenantId);
    }

    @PutMapping("/{tenantId}/status")
    public TenantStatusResponse updateStatus(@PathVariable String tenantId,
                                             @Valid @RequestBody TenantStatusUpdateRequest request) {
        return tenantAccessService.updateStatus(tenantId, request);
    }
}

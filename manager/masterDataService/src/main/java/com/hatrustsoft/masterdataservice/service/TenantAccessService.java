package com.hatrustsoft.masterdataservice.service;

import java.util.Locale;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import com.hatrustsoft.masterdataservice.dto.TenantStatusResponse;
import com.hatrustsoft.masterdataservice.dto.TenantStatusUpdateRequest;
import com.hatrustsoft.masterdataservice.model.TenantAccessEntity;
import com.hatrustsoft.masterdataservice.repository.TenantAccessRepository;

@Service
public class TenantAccessService {

    private final TenantAccessRepository tenantAccessRepository;
    private final CognitoTenantAccountService cognitoTenantAccountService;

    public TenantAccessService(TenantAccessRepository tenantAccessRepository,
                               CognitoTenantAccountService cognitoTenantAccountService) {
        this.tenantAccessRepository = tenantAccessRepository;
        this.cognitoTenantAccountService = cognitoTenantAccountService;
    }

    @Transactional
    public TenantStatusResponse getStatus(String tenantId) {
        TenantAccessEntity entity = getOrCreate(tenantId);
        return toResponse(entity);
    }

    @Transactional
    public TenantStatusResponse updateStatus(String tenantId, TenantStatusUpdateRequest request) {
        TenantAccessEntity entity = getOrCreate(tenantId);

        entity.setActive(Boolean.TRUE.equals(request.getActive()));
        entity.setReason(request.getReason());
        entity.setUpdatedBy(request.getUpdatedBy() == null || request.getUpdatedBy().isBlank()
                ? "manager-api"
            : request.getUpdatedBy().trim());

        TenantAccessEntity saved = tenantAccessRepository.save(entity);

        // Keep Cognito users in sync with tenant state when admin sync is enabled.
        cognitoTenantAccountService.syncTenantAccounts(saved.getTenantId(), saved.isActive());

        return toResponse(saved);
    }

    private TenantAccessEntity getOrCreate(String tenantId) {
        String normalized = normalizeTenantId(tenantId);
        return tenantAccessRepository.findById(normalized)
                .orElseGet(() -> {
                    TenantAccessEntity entity = new TenantAccessEntity();
                    entity.setTenantId(normalized);
                    entity.setActive(true);
                    entity.setUpdatedBy("system");
                    return tenantAccessRepository.save(entity);
                });
    }

    private String normalizeTenantId(String tenantId) {
        if (tenantId == null || tenantId.isBlank()) {
            throw new IllegalArgumentException("tenantId is required");
        }
        return tenantId.trim().toLowerCase(Locale.ROOT);
    }

    private TenantStatusResponse toResponse(TenantAccessEntity entity) {
        return new TenantStatusResponse(
                entity.getTenantId(),
                entity.isActive(),
                entity.getReason(),
                entity.getUpdatedBy(),
                entity.getUpdatedAt()
        );
    }
}

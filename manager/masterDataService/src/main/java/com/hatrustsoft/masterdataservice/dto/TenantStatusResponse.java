package com.hatrustsoft.masterdataservice.dto;

import java.time.OffsetDateTime;

public class TenantStatusResponse {

        private String tenantId;
        private boolean active;
        private String reason;
        private String updatedBy;
        private OffsetDateTime updatedAt;

        public TenantStatusResponse() {
        }

        public TenantStatusResponse(String tenantId,
                                                                boolean active,
                                                                String reason,
                                                                String updatedBy,
                                                                OffsetDateTime updatedAt) {
                this.tenantId = tenantId;
                this.active = active;
                this.reason = reason;
                this.updatedBy = updatedBy;
                this.updatedAt = updatedAt;
        }

        public String getTenantId() {
                return tenantId;
        }

        public void setTenantId(String tenantId) {
                this.tenantId = tenantId;
        }

        public boolean isActive() {
                return active;
        }

        public void setActive(boolean active) {
                this.active = active;
        }

        public String getReason() {
                return reason;
        }

        public void setReason(String reason) {
                this.reason = reason;
        }

        public String getUpdatedBy() {
                return updatedBy;
        }

        public void setUpdatedBy(String updatedBy) {
                this.updatedBy = updatedBy;
        }

        public OffsetDateTime getUpdatedAt() {
                return updatedAt;
        }

        public void setUpdatedAt(OffsetDateTime updatedAt) {
                this.updatedAt = updatedAt;
        }
}

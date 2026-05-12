package com.hatrustsoft.masterdataservice.dto;

import jakarta.validation.constraints.NotNull;

public class TenantStatusUpdateRequest {

        @NotNull
        private Boolean active;
        private String reason;
        private String updatedBy;

        public TenantStatusUpdateRequest() {
        }

        public TenantStatusUpdateRequest(Boolean active, String reason, String updatedBy) {
                this.active = active;
                this.reason = reason;
                this.updatedBy = updatedBy;
        }

        public Boolean getActive() {
                return active;
        }

        public void setActive(Boolean active) {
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
}

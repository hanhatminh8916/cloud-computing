package com.hatrustsoft.centralapigateway.dto;

import java.time.OffsetDateTime;
import java.util.List;

public class StockSummaryResponse {

        private OffsetDateTime generatedAt;
        private long totalSku;
        private long agent1TotalQuantity;
        private long agent2TotalQuantity;
        private long totalQuantity;
        private List<StockSummaryItemResponse> items;

        public StockSummaryResponse() {
        }

        public StockSummaryResponse(OffsetDateTime generatedAt,
                                                                long totalSku,
                                                                long agent1TotalQuantity,
                                                                long agent2TotalQuantity,
                                                                long totalQuantity,
                                                                List<StockSummaryItemResponse> items) {
                this.generatedAt = generatedAt;
                this.totalSku = totalSku;
                this.agent1TotalQuantity = agent1TotalQuantity;
                this.agent2TotalQuantity = agent2TotalQuantity;
                this.totalQuantity = totalQuantity;
                this.items = items;
        }

        public OffsetDateTime getGeneratedAt() {
                return generatedAt;
        }

        public void setGeneratedAt(OffsetDateTime generatedAt) {
                this.generatedAt = generatedAt;
        }

        public long getTotalSku() {
                return totalSku;
        }

        public void setTotalSku(long totalSku) {
                this.totalSku = totalSku;
        }

        public long getAgent1TotalQuantity() {
                return agent1TotalQuantity;
        }

        public void setAgent1TotalQuantity(long agent1TotalQuantity) {
                this.agent1TotalQuantity = agent1TotalQuantity;
        }

        public long getAgent2TotalQuantity() {
                return agent2TotalQuantity;
        }

        public void setAgent2TotalQuantity(long agent2TotalQuantity) {
                this.agent2TotalQuantity = agent2TotalQuantity;
        }

        public long getTotalQuantity() {
                return totalQuantity;
        }

        public void setTotalQuantity(long totalQuantity) {
                this.totalQuantity = totalQuantity;
        }

        public List<StockSummaryItemResponse> getItems() {
                return items;
        }

        public void setItems(List<StockSummaryItemResponse> items) {
                this.items = items;
        }
}

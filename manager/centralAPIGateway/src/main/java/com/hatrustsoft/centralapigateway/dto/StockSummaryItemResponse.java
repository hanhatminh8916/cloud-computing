package com.hatrustsoft.centralapigateway.dto;

public class StockSummaryItemResponse {

        private String sku;
        private String name;
        private long agent1Quantity;
        private long agent2Quantity;
        private long totalQuantity;

        public StockSummaryItemResponse() {
        }

        public StockSummaryItemResponse(String sku,
                                                                        String name,
                                                                        long agent1Quantity,
                                                                        long agent2Quantity,
                                                                        long totalQuantity) {
                this.sku = sku;
                this.name = name;
                this.agent1Quantity = agent1Quantity;
                this.agent2Quantity = agent2Quantity;
                this.totalQuantity = totalQuantity;
        }

        public String getSku() {
                return sku;
        }

        public void setSku(String sku) {
                this.sku = sku;
        }

        public String getName() {
                return name;
        }

        public void setName(String name) {
                this.name = name;
        }

        public long getAgent1Quantity() {
                return agent1Quantity;
        }

        public void setAgent1Quantity(long agent1Quantity) {
                this.agent1Quantity = agent1Quantity;
        }

        public long getAgent2Quantity() {
                return agent2Quantity;
        }

        public void setAgent2Quantity(long agent2Quantity) {
                this.agent2Quantity = agent2Quantity;
        }

        public long getTotalQuantity() {
                return totalQuantity;
        }

        public void setTotalQuantity(long totalQuantity) {
                this.totalQuantity = totalQuantity;
        }
}

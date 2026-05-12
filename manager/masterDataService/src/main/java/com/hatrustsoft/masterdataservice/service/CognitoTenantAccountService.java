package com.hatrustsoft.masterdataservice.service;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.cognitoidentityprovider.CognitoIdentityProviderClient;
import software.amazon.awssdk.services.cognitoidentityprovider.model.AdminDisableUserRequest;
import software.amazon.awssdk.services.cognitoidentityprovider.model.AdminEnableUserRequest;
import software.amazon.awssdk.services.cognitoidentityprovider.model.ListUsersInGroupRequest;
import software.amazon.awssdk.services.cognitoidentityprovider.model.ListUsersInGroupResponse;
import software.amazon.awssdk.services.cognitoidentityprovider.model.UserType;

@Service
public class CognitoTenantAccountService {

    private static final Logger log = LoggerFactory.getLogger(CognitoTenantAccountService.class);

    @Value("${security.sso.cognito.admin-enabled:false}")
    private boolean adminEnabled;

    @Value("${security.sso.cognito.user-pool-id:}")
    private String userPoolId;

    @Value("${security.sso.cognito.region:us-east-1}")
    private String region;

    public void syncTenantAccounts(String tenantId, boolean active) {
        if (!adminEnabled) {
            return;
        }

        if (!StringUtils.hasText(userPoolId)) {
            log.warn("Cognito admin sync is enabled but user-pool-id is empty.");
            return;
        }

        String groupName = resolveGroupName(tenantId);
        if (!StringUtils.hasText(groupName)) {
            log.warn("No Cognito group mapping for tenantId={}", tenantId);
            return;
        }

        try (CognitoIdentityProviderClient client = CognitoIdentityProviderClient.builder()
                .region(Region.of(region))
                .build()) {

            String nextToken = null;
            do {
                ListUsersInGroupRequest request = ListUsersInGroupRequest.builder()
                        .userPoolId(userPoolId)
                        .groupName(groupName)
                        .nextToken(nextToken)
                        .build();

                ListUsersInGroupResponse response = client.listUsersInGroup(request);
                for (UserType user : response.users()) {
                    if (active) {
                        client.adminEnableUser(AdminEnableUserRequest.builder()
                                .userPoolId(userPoolId)
                                .username(user.username())
                                .build());
                    } else {
                        client.adminDisableUser(AdminDisableUserRequest.builder()
                                .userPoolId(userPoolId)
                                .username(user.username())
                                .build());
                    }
                }

                nextToken = response.nextToken();
            } while (StringUtils.hasText(nextToken));

            log.info("Cognito sync completed for tenantId={} active={}", tenantId, active);
        } catch (Exception ex) {
            log.error("Cognito sync failed for tenantId={} active={}: {}", tenantId, active, ex.getMessage());
        }
    }

    private String resolveGroupName(String tenantId) {
        if (!StringUtils.hasText(tenantId)) {
            return null;
        }

        return switch (tenantId.trim().toLowerCase()) {
            case "agent1" -> "AGENT1";
            case "agent2" -> "AGENT2";
            case "manager" -> "MANAGER";
            default -> null;
        };
    }
}

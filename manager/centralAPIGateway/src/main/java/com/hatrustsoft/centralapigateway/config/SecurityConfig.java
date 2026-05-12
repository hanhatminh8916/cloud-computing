package com.hatrustsoft.centralapigateway.config;

import java.util.ArrayList;
import java.util.Collection;
import java.util.List;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.convert.converter.Converter;
import org.springframework.security.authentication.AbstractAuthenticationToken;
import org.springframework.security.config.Customizer;
import org.springframework.security.config.annotation.method.configuration.EnableMethodSecurity;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.core.authority.SimpleGrantedAuthority;
import org.springframework.security.oauth2.jwt.Jwt;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationConverter;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.intercept.AuthorizationFilter;

import com.hatrustsoft.centralapigateway.filter.TenantAccessFilter;

@Configuration
@EnableMethodSecurity
public class SecurityConfig {

    @Value("${security.sso.enabled:false}")
    private boolean ssoEnabled;

    @Bean
    public SecurityFilterChain securityFilterChain(HttpSecurity http,
                                                   TenantAccessFilter tenantAccessFilter) throws Exception {
        http
                .csrf(AbstractHttpConfigurer::disable)
                .cors(Customizer.withDefaults())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .addFilterBefore(tenantAccessFilter, AuthorizationFilter.class);

        if (!ssoEnabled) {
            http.authorizeHttpRequests(auth -> auth.anyRequest().permitAll());
            return http.build();
        }

        http.authorizeHttpRequests(auth -> auth
            .requestMatchers("/actuator/**").permitAll()
            .requestMatchers("/api/auth/config").permitAll()
            .requestMatchers("/api/auth/login").permitAll()
            .requestMatchers("/api/auth/refresh").permitAll()
            .requestMatchers("/api/manager/**").hasRole("MANAGER")
            .requestMatchers("/api/agent1/**").hasAnyRole("AGENT1", "MANAGER")
            .requestMatchers("/api/agent2/**").hasAnyRole("AGENT2", "MANAGER")
            .anyRequest().authenticated()
        );

        http.oauth2ResourceServer(resource -> resource.jwt(jwt ->
                jwt.jwtAuthenticationConverter(jwtAuthenticationConverter())
        ));

        return http.build();
    }

    @Bean
    public Converter<Jwt, ? extends AbstractAuthenticationToken> jwtAuthenticationConverter() {
        JwtAuthenticationConverter converter = new JwtAuthenticationConverter();
        converter.setJwtGrantedAuthoritiesConverter(this::extractAuthorities);
        return converter;
    }

    private Collection<GrantedAuthority> extractAuthorities(Jwt jwt) {
        List<GrantedAuthority> authorities = new ArrayList<>();

        Object groups = jwt.getClaims().get("cognito:groups");
        if (groups instanceof Collection<?> groupCollection) {
            for (Object group : groupCollection) {
                String groupName = String.valueOf(group).trim();
                if (!groupName.isBlank()) {
                    authorities.add(new SimpleGrantedAuthority("ROLE_" + groupName.toUpperCase()));
                }
            }
        }

        Object scope = jwt.getClaims().get("scope");
        if (scope instanceof String scopeString && !scopeString.isBlank()) {
            String[] split = scopeString.trim().split("\\s+");
            for (String item : split) {
                authorities.add(new SimpleGrantedAuthority("SCOPE_" + item));
            }
        }

        return authorities;
    }
}

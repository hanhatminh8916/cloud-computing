package com.hatrustsoft.masterdataservice.repository;

import org.springframework.data.jpa.repository.JpaRepository;

import com.hatrustsoft.masterdataservice.model.TenantAccessEntity;

public interface TenantAccessRepository extends JpaRepository<TenantAccessEntity, String> {
}

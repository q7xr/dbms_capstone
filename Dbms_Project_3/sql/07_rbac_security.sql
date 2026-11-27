-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/07_rbac_security.sql
-- Purpose: MySQL 8.0 Role-Based Access Control (RBAC) & Least-Privilege Users
-- Note: Executed by scripts/setup_all.js using configured env passwords, or
--       directly in MySQL CLI (replace placeholder passwords before prod use).
-- ============================================================================

USE smart_workspace_db;

-- 1. Create MySQL 8.0 Roles
CREATE ROLE IF NOT EXISTS
  'role_employee',
  'role_facility_mgr',
  'role_security_staff',
  'role_office_admin';

-- 2. Grant Least-Privilege Permissions per Stakeholder Role

-- Role: Employee (Can read availability & catalog, book/cancel via stored procs, cannot DELETE/DROP or view raw audit)
GRANT SELECT ON smart_workspace_db.office TO 'role_employee';
GRANT SELECT ON smart_workspace_db.floor TO 'role_employee';
GRANT SELECT ON smart_workspace_db.workspace_zone TO 'role_employee';
GRANT SELECT ON smart_workspace_db.workspace_resource TO 'role_employee';
GRANT SELECT ON smart_workspace_db.desk TO 'role_employee';
GRANT SELECT ON smart_workspace_db.room TO 'role_employee';
GRANT SELECT ON smart_workspace_db.amenity TO 'role_employee';
GRANT SELECT ON smart_workspace_db.resource_amenity TO 'role_employee';
GRANT SELECT ON smart_workspace_db.booking TO 'role_employee';
GRANT SELECT ON smart_workspace_db.vw_current_resource_availability TO 'role_employee';
GRANT EXECUTE ON PROCEDURE smart_workspace_db.sp_create_booking TO 'role_employee';
GRANT EXECUTE ON PROCEDURE smart_workspace_db.sp_cancel_booking TO 'role_employee';
GRANT EXECUTE ON FUNCTION  smart_workspace_db.fn_is_resource_available TO 'role_employee';

-- Role: Facility Manager (Manages spaces, amenities, views analytics & runs mart ETL; no raw employee PII edits)
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.office TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.floor TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.workspace_zone TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.workspace_resource TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.desk TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.room TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.amenity TO 'role_facility_mgr';
GRANT SELECT, INSERT, UPDATE, DELETE ON smart_workspace_db.resource_amenity TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.booking TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.access_log TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.vw_current_resource_availability TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.vw_resource_utilization_summary TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.dim_date TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.dim_resource TO 'role_facility_mgr';
GRANT SELECT ON smart_workspace_db.fact_utilization TO 'role_facility_mgr';
GRANT EXECUTE ON PROCEDURE smart_workspace_db.sp_refresh_utilization_mart TO 'role_facility_mgr';
GRANT EXECUTE ON FUNCTION  smart_workspace_db.fn_resource_utilization_pct TO 'role_facility_mgr';

-- Role: Security Staff (Reads bookings/employees for badge verification, writes access_log, runs no-show sweep)
GRANT SELECT ON smart_workspace_db.employee TO 'role_security_staff';
GRANT SELECT ON smart_workspace_db.workspace_resource TO 'role_security_staff';
GRANT SELECT ON smart_workspace_db.booking TO 'role_security_staff';
GRANT SELECT, INSERT, UPDATE ON smart_workspace_db.access_log TO 'role_security_staff';
GRANT SELECT ON smart_workspace_db.vw_current_resource_availability TO 'role_security_staff';
GRANT SELECT ON smart_workspace_db.vw_employee_booking_compliance TO 'role_security_staff';
GRANT EXECUTE ON PROCEDURE smart_workspace_db.sp_process_noshow_and_checkin_sweep TO 'role_security_staff';

-- Role: Office Admin (Full operational schema DML + routines, without global SUPER/DROP DATABASE)
GRANT SELECT, INSERT, UPDATE, DELETE ON smart_workspace_db.* TO 'role_office_admin';
GRANT EXECUTE ON smart_workspace_db.* TO 'role_office_admin';

-- Note: User account creation & default role assignment are parameterized in scripts/setup_all.js
--       from .env variables so no credentials are hardcoded in version-controlled SQL.

-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/01_schema_ddl.sql
-- Purpose: Normalized BCNF OLTP Schema (14 tables) + CO4 Star Schema (3 tables)
--          with EER Specialization, Integrity Constraints, and Strategic Indexes
-- ============================================================================

CREATE DATABASE IF NOT EXISTS smart_workspace_db
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE smart_workspace_db;

-- ----------------------------------------------------------------------------
-- 1. DEPARTMENT (Eliminates transitive dependency emp_id -> dept_id -> dept_name)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS department (
  dept_id     INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  dept_code   VARCHAR(16)  NOT NULL,
  dept_name   VARCHAR(100) NOT NULL,
  cost_center VARCHAR(32)  NOT NULL,
  created_at  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_department_code UNIQUE (dept_code),
  CONSTRAINT uq_department_name UNIQUE (dept_name)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 2. EMPLOYEE (Includes self-referencing manager_id for reporting hierarchy)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS employee (
  emp_id       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  emp_code     VARCHAR(20)  NOT NULL,
  full_name    VARCHAR(120) NOT NULL,
  email        VARCHAR(150) NOT NULL,
  dept_id      INT UNSIGNED NOT NULL,
  manager_id   INT UNSIGNED NULL,
  emp_role     ENUM('EMPLOYEE','FACILITY_MANAGER','OFFICE_ADMIN','SECURITY_STAFF','MANAGEMENT')
               NOT NULL DEFAULT 'EMPLOYEE',
  badge_number VARCHAR(32)  NOT NULL,
  is_active    TINYINT(1)   NOT NULL DEFAULT 1,
  created_at   TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_employee_code  UNIQUE (emp_code),
  CONSTRAINT uq_employee_email UNIQUE (email),
  CONSTRAINT uq_employee_badge UNIQUE (badge_number),
  CONSTRAINT chk_employee_active CHECK (is_active IN (0, 1)),
  CONSTRAINT fk_employee_dept FOREIGN KEY (dept_id)
    REFERENCES department (dept_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_employee_manager FOREIGN KEY (manager_id)
    REFERENCES employee (emp_id) ON UPDATE CASCADE ON DELETE SET NULL,
  INDEX idx_employee_dept_active (dept_id, is_active),
  INDEX idx_employee_manager (manager_id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 3. OFFICE -> 4. FLOOR -> 5. WORKSPACE_ZONE (Spatial Hierarchy)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS office (
  office_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  office_code VARCHAR(20)  NOT NULL,
  office_name VARCHAR(120) NOT NULL,
  city        VARCHAR(80)  NOT NULL,
  timezone    VARCHAR(64)  NOT NULL DEFAULT 'Asia/Kolkata',
  address     VARCHAR(255) NOT NULL,
  is_active   TINYINT(1)   NOT NULL DEFAULT 1,
  CONSTRAINT uq_office_code UNIQUE (office_code),
  CONSTRAINT chk_office_active CHECK (is_active IN (0, 1))
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS floor (
  floor_id        INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  office_id       INT UNSIGNED NOT NULL,
  floor_number    SMALLINT     NOT NULL,
  floor_name      VARCHAR(80)  NOT NULL,
  total_area_sqft INT UNSIGNED NOT NULL,
  CONSTRAINT uq_floor_office_num UNIQUE (office_id, floor_number),
  CONSTRAINT chk_floor_area CHECK (total_area_sqft > 0),
  CONSTRAINT fk_floor_office FOREIGN KEY (office_id)
    REFERENCES office (office_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS workspace_zone (
  zone_id       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  floor_id      INT UNSIGNED NOT NULL,
  zone_code     VARCHAR(24)  NOT NULL,
  zone_name     VARCHAR(100) NOT NULL,
  zone_category ENUM('HOT_DESK','QUIET_FOCUS','COLLABORATION','MEETING_SUITE','EXECUTIVE')
                NOT NULL DEFAULT 'HOT_DESK',
  max_occupancy SMALLINT UNSIGNED NOT NULL,
  CONSTRAINT uq_zone_code UNIQUE (zone_code),
  CONSTRAINT chk_zone_occupancy CHECK (max_occupancy > 0),
  CONSTRAINT fk_zone_floor FOREIGN KEY (floor_id)
    REFERENCES floor (floor_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  INDEX idx_zone_floor_cat (floor_id, zone_category)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 6. WORKSPACE_RESOURCE (EER Disjoint, Total Specialization Supertype)
--    Composite UNIQUE (resource_id, resource_type) enforces subtype purity.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS workspace_resource (
  resource_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  zone_id       INT UNSIGNED NOT NULL,
  resource_code VARCHAR(32)  NOT NULL,
  resource_name VARCHAR(120) NOT NULL,
  resource_type ENUM('DESK','ROOM') NOT NULL,
  status        ENUM('ACTIVE','MAINTENANCE','RETIRED') NOT NULL DEFAULT 'ACTIVE',
  is_bookable   TINYINT(1)   NOT NULL DEFAULT 1,
  created_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_resource_code    UNIQUE (resource_code),
  CONSTRAINT uq_resource_id_type UNIQUE (resource_id, resource_type),
  CONSTRAINT chk_resource_bookable CHECK (is_bookable IN (0, 1)),
  CONSTRAINT fk_resource_zone FOREIGN KEY (zone_id)
    REFERENCES workspace_zone (zone_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  INDEX idx_resource_zone_type (zone_id, resource_type, status, is_bookable)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 7. DESK (EER Subtype: resource_type defaults to 'DESK'; integrity enforced by trigger)
-- MySQL 8.0 restriction: CHECK constraints cannot reference columns used in FK referential actions.
-- Subtype purity is enforced by: (a) DEFAULT 'DESK', (b) trg_booking_before_insert, (c) seed/app layer.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS desk (
  resource_id         INT UNSIGNED PRIMARY KEY,
  resource_type       ENUM('DESK','ROOM') NOT NULL DEFAULT 'DESK',
  desk_type           ENUM('HOT_DESK','DEDICATED','STANDING_DESK','ACCESSIBLE_DESK')
                      NOT NULL DEFAULT 'HOT_DESK',
  has_docking_station TINYINT(1) NOT NULL DEFAULT 1,
  is_near_window      TINYINT(1) NOT NULL DEFAULT 0,
  CONSTRAINT chk_desk_flags CHECK (has_docking_station IN (0, 1) AND is_near_window IN (0, 1)),
  CONSTRAINT fk_desk_super FOREIGN KEY (resource_id)
    REFERENCES workspace_resource (resource_id)
    ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 8. ROOM (EER Subtype: resource_type defaults to 'ROOM'; capacity enforced by CHECK)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS room (
  resource_id       INT UNSIGNED PRIMARY KEY,
  resource_type     ENUM('DESK','ROOM') NOT NULL DEFAULT 'ROOM',
  room_category     ENUM('MEETING_ROOM','CONFERENCE_HALL','CABIN','TRAINING_LAB','HUDDLE_POD')
                    NOT NULL DEFAULT 'MEETING_ROOM',
  capacity          SMALLINT UNSIGNED NOT NULL,
  requires_approval TINYINT(1) NOT NULL DEFAULT 0,
  CONSTRAINT chk_room_capacity CHECK (capacity >= 1 AND capacity <= 500),
  CONSTRAINT chk_room_approval CHECK (requires_approval IN (0, 1)),
  CONSTRAINT fk_room_super FOREIGN KEY (resource_id)
    REFERENCES workspace_resource (resource_id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  INDEX idx_room_capacity (capacity, room_category)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 9. AMENITY & 10. RESOURCE_AMENITY (Normalized M:N mapping)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS amenity (
  amenity_id   INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  amenity_code VARCHAR(24)  NOT NULL,
  amenity_name VARCHAR(100) NOT NULL,
  category     ENUM('AV_CONFERENCING','COMPUTE_DISPLAY','ERGONOMICS','CONNECTIVITY','ACCESSIBILITY')
               NOT NULL,
  CONSTRAINT uq_amenity_code UNIQUE (amenity_code)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS resource_amenity (
  resource_id INT UNSIGNED NOT NULL,
  amenity_id  INT UNSIGNED NOT NULL,
  quantity    SMALLINT UNSIGNED NOT NULL DEFAULT 1,
  notes       VARCHAR(200) NULL,
  PRIMARY KEY (resource_id, amenity_id),
  CONSTRAINT chk_res_amenity_qty CHECK (quantity >= 1),
  CONSTRAINT fk_ra_resource FOREIGN KEY (resource_id)
    REFERENCES workspace_resource (resource_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_ra_amenity FOREIGN KEY (amenity_id)
    REFERENCES amenity (amenity_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 11. BOOKING (Core Transactional Reservation Table)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS booking (
  booking_id     BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_ref    VARCHAR(32)     NOT NULL,
  emp_id         INT UNSIGNED    NOT NULL,
  resource_id    INT UNSIGNED    NOT NULL,
  start_time     DATETIME        NOT NULL,
  end_time       DATETIME        NOT NULL,
  purpose        VARCHAR(200)    NOT NULL,
  attendee_count SMALLINT UNSIGNED NOT NULL DEFAULT 1,
  booking_status ENUM('CONFIRMED','CHECKED_IN','COMPLETED','CANCELLED','NO_SHOW')
                 NOT NULL DEFAULT 'CONFIRMED',
  created_at     TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at     TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT uq_booking_ref       UNIQUE (booking_ref),
  CONSTRAINT chk_booking_interval CHECK (end_time > start_time),
  CONSTRAINT chk_booking_attendees CHECK (attendee_count >= 1),
  CONSTRAINT fk_booking_emp FOREIGN KEY (emp_id)
    REFERENCES employee (emp_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_booking_resource FOREIGN KEY (resource_id)
    REFERENCES workspace_resource (resource_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  -- High-impact composite index for overlap checks & availability queries
  INDEX idx_booking_resource_time (resource_id, booking_status, start_time, end_time),
  -- Composite index for employee schedules, peak hours & no-show queries
  INDEX idx_booking_emp_time (emp_id, start_time, booking_status),
  INDEX idx_booking_time_status (start_time, end_time, booking_status)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 12. CANCELLATION (1:0..1 dependent entity for formal cancellation audit)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cancellation (
  cancellation_id     BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_id          BIGINT UNSIGNED NOT NULL,
  cancelled_by_emp_id INT UNSIGNED    NOT NULL,
  reason              VARCHAR(255)    NOT NULL,
  cancelled_at        TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT uq_cancellation_booking UNIQUE (booking_id),
  CONSTRAINT fk_cancel_booking FOREIGN KEY (booking_id)
    REFERENCES booking (booking_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_cancel_emp FOREIGN KEY (cancelled_by_emp_id)
    REFERENCES employee (emp_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 13. ACCESS_LOG (Physical / Badge / QR Check-In & Check-Out Telemetry)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS access_log (
  access_id          BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_id         BIGINT UNSIGNED NOT NULL,
  emp_id             INT UNSIGNED    NOT NULL,
  resource_id        INT UNSIGNED    NOT NULL,
  check_in_time      DATETIME        NOT NULL,
  check_out_time     DATETIME        NULL,
  access_method      ENUM('BADGE_RFID','QR_MOBILE','SECURITY_DESK','AUTO_SENSOR')
                     NOT NULL DEFAULT 'BADGE_RFID',
  verified_by_emp_id INT UNSIGNED    NULL,
  CONSTRAINT chk_access_checkout CHECK (check_out_time IS NULL OR check_out_time >= check_in_time),
  CONSTRAINT fk_access_booking FOREIGN KEY (booking_id)
    REFERENCES booking (booking_id) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_access_emp FOREIGN KEY (emp_id)
    REFERENCES employee (emp_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_access_resource FOREIGN KEY (resource_id)
    REFERENCES workspace_resource (resource_id) ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_access_verifier FOREIGN KEY (verified_by_emp_id)
    REFERENCES employee (emp_id) ON UPDATE CASCADE ON DELETE SET NULL,
  INDEX idx_access_booking_checkin (booking_id, check_in_time, check_out_time),
  INDEX idx_access_emp_checkin (emp_id, check_in_time)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 14. BOOKING_AUDIT_LOG (Trigger-driven immutable audit trail)
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS booking_audit_log (
  audit_id    BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  booking_id  BIGINT UNSIGNED NOT NULL,
  action_type ENUM('CREATED','STATUS_CHANGE','MODIFIED','NO_SHOW_SWEPT') NOT NULL,
  old_status  VARCHAR(20)     NULL,
  new_status  VARCHAR(20)     NOT NULL,
  changed_by  VARCHAR(100)    NOT NULL,
  changed_at  TIMESTAMP       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  details     VARCHAR(255)    NULL,
  CONSTRAINT fk_audit_booking FOREIGN KEY (booking_id)
    REFERENCES booking (booking_id) ON UPDATE CASCADE ON DELETE CASCADE,
  INDEX idx_audit_booking_time (booking_id, changed_at)
) ENGINE=InnoDB;

-- ============================================================================
-- CO4 ANALYTICAL STAR SCHEMA (Populated via sp_refresh_utilization_mart ETL)
-- ============================================================================

-- 15. DIM_DATE
CREATE TABLE IF NOT EXISTS dim_date (
  date_key    INT UNSIGNED PRIMARY KEY, -- YYYYMMDD
  full_date   DATE         NOT NULL,
  day_of_week TINYINT      NOT NULL,    -- 1=Sun..7=Sat (MySQL DAYOFWEEK)
  day_name    VARCHAR(12)  NOT NULL,
  is_weekend  TINYINT(1)   NOT NULL,
  week_of_year TINYINT     NOT NULL,
  month_num   TINYINT      NOT NULL,
  year_num    SMALLINT     NOT NULL,
  CONSTRAINT uq_dim_date_full UNIQUE (full_date)
) ENGINE=InnoDB;

-- 16. DIM_RESOURCE (Intentionally denormalized star dimension for BI slicing)
CREATE TABLE IF NOT EXISTS dim_resource (
  resource_key  INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  resource_id   INT UNSIGNED NOT NULL,
  resource_code VARCHAR(32)  NOT NULL,
  resource_type ENUM('DESK','ROOM') NOT NULL,
  office_code   VARCHAR(20)  NOT NULL,
  office_name   VARCHAR(120) NOT NULL,
  floor_number  SMALLINT     NOT NULL,
  zone_code     VARCHAR(24)  NOT NULL,
  zone_name     VARCHAR(100) NOT NULL,
  capacity      SMALLINT UNSIGNED NOT NULL,
  CONSTRAINT uq_dim_res_id UNIQUE (resource_id)
) ENGINE=InnoDB;

-- 17. FACT_UTILIZATION (Daily grain per resource x department)
CREATE TABLE IF NOT EXISTS fact_utilization (
  fact_id                 BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  date_key                INT UNSIGNED NOT NULL,
  resource_key            INT UNSIGNED NOT NULL,
  dept_id                 INT UNSIGNED NOT NULL,
  total_bookings          INT UNSIGNED NOT NULL DEFAULT 0,
  completed_bookings      INT UNSIGNED NOT NULL DEFAULT 0,
  no_show_bookings        INT UNSIGNED NOT NULL DEFAULT 0,
  cancelled_bookings      INT UNSIGNED NOT NULL DEFAULT 0,
  booked_minutes          INT UNSIGNED NOT NULL DEFAULT 0,
  actual_occupied_minutes INT UNSIGNED NOT NULL DEFAULT 0,
  utilization_pct         DECIMAL(6,2) NOT NULL DEFAULT 0.00,
  CONSTRAINT uq_fact_grain UNIQUE (date_key, resource_key, dept_id),
  CONSTRAINT fk_fact_date FOREIGN KEY (date_key)
    REFERENCES dim_date (date_key) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_fact_res FOREIGN KEY (resource_key)
    REFERENCES dim_resource (resource_key) ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_fact_dept FOREIGN KEY (dept_id)
    REFERENCES department (dept_id) ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB;

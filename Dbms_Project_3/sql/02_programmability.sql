-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/02_programmability.sql
-- Purpose: Views (3), Functions (2), Triggers (6), Stored Procedures (4, incl. Cursor & ETL)
-- ============================================================================

USE smart_workspace_db;

-- ----------------------------------------------------------------------------
-- VIEWS
-- ----------------------------------------------------------------------------

-- View 1: Live current availability at CURRENT_TIMESTAMP (Mandatory Section 7)
DROP VIEW IF EXISTS vw_current_resource_availability;
CREATE VIEW vw_current_resource_availability AS
SELECT
  wr.resource_id,
  wr.resource_code,
  wr.resource_name,
  wr.resource_type,
  o.office_code,
  o.office_name,
  f.floor_number,
  wz.zone_code,
  wz.zone_name,
  wz.zone_category,
  COALESCE(r.capacity, 1) AS capacity,
  wr.status AS resource_status,
  wr.is_bookable,
  COALESCE(
    (SELECT GROUP_CONCAT(a.amenity_name ORDER BY a.amenity_name SEPARATOR ', ')
     FROM resource_amenity ra
     JOIN amenity a ON a.amenity_id = ra.amenity_id
     WHERE ra.resource_id = wr.resource_id),
    'Standard'
  ) AS amenities,
  CASE
    WHEN wr.status <> 'ACTIVE' OR wr.is_bookable = 0 THEN 'UNAVAILABLE'
    WHEN EXISTS (
      SELECT 1 FROM booking b
      WHERE b.resource_id = wr.resource_id
        AND b.booking_status = 'CHECKED_IN'
        AND b.start_time <= NOW()
        AND b.end_time   >  NOW()
    ) THEN 'OCCUPIED_NOW'
    WHEN EXISTS (
      SELECT 1 FROM booking b
      WHERE b.resource_id = wr.resource_id
        AND b.booking_status = 'CONFIRMED'
        AND b.start_time <= NOW()
        AND b.end_time   >  NOW()
    ) THEN 'RESERVED_NOW'
    ELSE 'AVAILABLE'
  END AS live_availability_status
FROM workspace_resource wr
JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
JOIN floor f           ON f.floor_id = wz.floor_id
JOIN office o          ON o.office_id = f.office_id
LEFT JOIN room r       ON r.resource_id = wr.resource_id;

-- View 2: Resource Utilization Summary (Booked vs Actual Occupied Minutes)
DROP VIEW IF EXISTS vw_resource_utilization_summary;
CREATE VIEW vw_resource_utilization_summary AS
SELECT
  wr.resource_id,
  wr.resource_code,
  wr.resource_name,
  wr.resource_type,
  o.office_code,
  wz.zone_code,
  wz.zone_name,
  COALESCE(r.capacity, 1) AS capacity,
  COUNT(b.booking_id) AS total_bookings,
  SUM(CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED') THEN 1 ELSE 0 END) AS valid_bookings,
  SUM(CASE WHEN b.booking_status = 'COMPLETED' THEN 1 ELSE 0 END) AS completed_bookings,
  SUM(CASE WHEN b.booking_status = 'NO_SHOW' THEN 1 ELSE 0 END) AS no_show_bookings,
  SUM(CASE WHEN b.booking_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_bookings,
  COALESCE(SUM(
    CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
         THEN TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)
         ELSE 0 END
  ), 0) AS booked_minutes,
  COALESCE(SUM(
    CASE WHEN al.access_id IS NOT NULL
         THEN TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time))
         ELSE 0 END
  ), 0) AS occupied_minutes
FROM workspace_resource wr
JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
JOIN floor f           ON f.floor_id = wz.floor_id
JOIN office o          ON o.office_id = f.office_id
LEFT JOIN room r       ON r.resource_id = wr.resource_id
LEFT JOIN booking b    ON b.resource_id = wr.resource_id
LEFT JOIN access_log al ON al.booking_id = b.booking_id
GROUP BY wr.resource_id, wr.resource_code, wr.resource_name, wr.resource_type,
         o.office_code, wz.zone_code, wz.zone_name, COALESCE(r.capacity, 1);

-- View 3: Employee Booking Compliance & Manager Hierarchy (SELF JOIN)
DROP VIEW IF EXISTS vw_employee_booking_compliance;
CREATE VIEW vw_employee_booking_compliance AS
SELECT
  e.emp_id,
  e.emp_code,
  e.full_name,
  e.emp_role,
  d.dept_code,
  d.dept_name,
  m.full_name AS manager_name,
  COUNT(b.booking_id) AS total_bookings,
  SUM(CASE WHEN b.booking_status = 'NO_SHOW' THEN 1 ELSE 0 END) AS no_show_count,
  SUM(CASE WHEN b.booking_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_count,
  SUM(CASE WHEN al.access_id IS NOT NULL THEN 1 ELSE 0 END) AS checked_in_count
FROM employee e
JOIN department d ON d.dept_id = e.dept_id
LEFT JOIN employee m ON m.emp_id = e.manager_id
LEFT JOIN booking b ON b.emp_id = e.emp_id
LEFT JOIN access_log al ON al.booking_id = b.booking_id
GROUP BY e.emp_id, e.emp_code, e.full_name, e.emp_role,
         d.dept_code, d.dept_name, m.full_name;

-- ----------------------------------------------------------------------------
-- STORED FUNCTIONS
-- ----------------------------------------------------------------------------

DELIMITER $$

DROP FUNCTION IF EXISTS fn_is_resource_available$$
CREATE FUNCTION fn_is_resource_available(
  p_resource_id INT UNSIGNED,
  p_start_time  DATETIME,
  p_end_time    DATETIME
) RETURNS TINYINT(1)
READS SQL DATA
BEGIN
  DECLARE v_bookable TINYINT(1) DEFAULT 0;
  DECLARE v_conflict_count INT DEFAULT 0;

  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
    RETURN 0;
  END IF;

  SELECT CASE WHEN status = 'ACTIVE' AND is_bookable = 1 THEN 1 ELSE 0 END
  INTO v_bookable
  FROM workspace_resource
  WHERE resource_id = p_resource_id;

  IF COALESCE(v_bookable, 0) = 0 THEN
    RETURN 0;
  END IF;

  SELECT COUNT(*)
  INTO v_conflict_count
  FROM booking
  WHERE resource_id = p_resource_id
    AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
    AND start_time < p_end_time
    AND end_time   > p_start_time;

  RETURN IF(v_conflict_count = 0, 1, 0);
END$$

DROP FUNCTION IF EXISTS fn_resource_utilization_pct$$
CREATE FUNCTION fn_resource_utilization_pct(
  p_resource_id INT UNSIGNED,
  p_from_dt     DATETIME,
  p_to_dt       DATETIME
) RETURNS DECIMAL(6,2)
READS SQL DATA
BEGIN
  DECLARE v_window_minutes DECIMAL(12,2);
  DECLARE v_booked_minutes DECIMAL(12,2);

  -- Assume 10 productive office hours (600 mins) per day in the window
  SET v_window_minutes = GREATEST(TIMESTAMPDIFF(DAY, DATE(p_from_dt), DATE(p_to_dt)) + 1, 1) * 600.0;

  SELECT COALESCE(SUM(
    TIMESTAMPDIFF(
      MINUTE,
      GREATEST(start_time, p_from_dt),
      LEAST(end_time, p_to_dt)
    )
  ), 0)
  INTO v_booked_minutes
  FROM booking
  WHERE resource_id = p_resource_id
    AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
    AND start_time < p_to_dt
    AND end_time   > p_from_dt;

  RETURN ROUND(LEAST((v_booked_minutes / v_window_minutes) * 100.0, 100.00), 2);
END$$

-- ----------------------------------------------------------------------------
-- TRIGGERS (Defense-in-depth invariants + Audit + Check-In/Out state automation)
-- ----------------------------------------------------------------------------

DROP TRIGGER IF EXISTS trg_booking_before_insert$$
CREATE TRIGGER trg_booking_before_insert
BEFORE INSERT ON booking
FOR EACH ROW
BEGIN
  DECLARE v_emp_active  TINYINT(1) DEFAULT 0;
  DECLARE v_res_status  VARCHAR(20);
  DECLARE v_res_type    VARCHAR(10);
  DECLARE v_is_bookable TINYINT(1) DEFAULT 0;
  DECLARE v_capacity    INT DEFAULT 1;
  DECLARE v_overlap_cnt INT DEFAULT 0;

  IF NEW.end_time <= NEW.start_time THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-1 violation: booking end_time must be strictly after start_time.';
  END IF;

  IF NEW.attendee_count < 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-1 violation: attendee_count must be at least 1.';
  END IF;

  SELECT is_active INTO v_emp_active
  FROM employee
  WHERE emp_id = NEW.emp_id;

  IF COALESCE(v_emp_active, 0) <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-10 violation: inactive or unknown employee cannot hold a booking.';
  END IF;

  SELECT status, is_bookable, resource_type
  INTO v_res_status, v_is_bookable, v_res_type
  FROM workspace_resource
  WHERE resource_id = NEW.resource_id;

  IF v_res_status IS NULL THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Invalid workspace resource_id.';
  END IF;

  IF v_res_status <> 'ACTIVE' OR v_is_bookable <> 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-3 violation: resource is not ACTIVE/bookable.';
  END IF;

  IF v_res_type = 'DESK' THEN
    IF NEW.attendee_count > 1 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'BR-2 violation: a DESK booking cannot exceed 1 attendee.';
    END IF;
  ELSE
    SELECT capacity INTO v_capacity FROM room WHERE resource_id = NEW.resource_id;
    IF NEW.attendee_count > COALESCE(v_capacity, 1) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'BR-2 violation: attendee_count exceeds room capacity.';
    END IF;
  END IF;

  IF NEW.booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED') THEN
    SELECT COUNT(*) INTO v_overlap_cnt
    FROM booking
    WHERE resource_id = NEW.resource_id
      AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
      AND start_time < NEW.end_time
      AND end_time   > NEW.start_time;

    IF v_overlap_cnt > 0 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'BR-4 conflict: overlapping reservation already exists for this resource and time window.';
    END IF;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_booking_before_update$$
CREATE TRIGGER trg_booking_before_update
BEFORE UPDATE ON booking
FOR EACH ROW
BEGIN
  DECLARE v_res_type    VARCHAR(10);
  DECLARE v_capacity    INT DEFAULT 1;
  DECLARE v_overlap_cnt INT DEFAULT 0;

  IF NEW.end_time <= NEW.start_time THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-1 violation: booking end_time must be strictly after start_time.';
  END IF;

  IF OLD.booking_status IN ('CANCELLED', 'COMPLETED') AND NEW.booking_status <> OLD.booking_status THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-6 violation: cannot transition out of terminal CANCELLED or COMPLETED status.';
  END IF;

  SELECT resource_type INTO v_res_type
  FROM workspace_resource
  WHERE resource_id = NEW.resource_id;

  IF v_res_type = 'DESK' AND NEW.attendee_count > 1 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'BR-2 violation: DESK attendee_count cannot exceed 1.';
  ELSEIF v_res_type = 'ROOM' THEN
    SELECT capacity INTO v_capacity FROM room WHERE resource_id = NEW.resource_id;
    IF NEW.attendee_count > COALESCE(v_capacity, 1) THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'BR-2 violation: attendee_count exceeds room capacity.';
    END IF;
  END IF;

  IF NEW.booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED') THEN
    SELECT COUNT(*) INTO v_overlap_cnt
    FROM booking
    WHERE resource_id = NEW.resource_id
      AND booking_id <> OLD.booking_id
      AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
      AND start_time < NEW.end_time
      AND end_time   > NEW.start_time;

    IF v_overlap_cnt > 0 THEN
      SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'BR-4 conflict: updated booking overlaps an existing active reservation.';
    END IF;
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_booking_after_insert_audit$$
CREATE TRIGGER trg_booking_after_insert_audit
AFTER INSERT ON booking
FOR EACH ROW
BEGIN
  INSERT INTO booking_audit_log (booking_id, action_type, old_status, new_status, changed_by, details)
  VALUES (
    NEW.booking_id,
    'CREATED',
    NULL,
    NEW.booking_status,
    CURRENT_USER(),
    CONCAT('Booking ', NEW.booking_ref, ' created for resource_id=', NEW.resource_id)
  );
END$$

DROP TRIGGER IF EXISTS trg_booking_after_update_audit$$
CREATE TRIGGER trg_booking_after_update_audit
AFTER UPDATE ON booking
FOR EACH ROW
BEGIN
  IF OLD.booking_status <> NEW.booking_status
     OR OLD.start_time <> NEW.start_time
     OR OLD.end_time <> NEW.end_time
     OR OLD.resource_id <> NEW.resource_id THEN
    INSERT INTO booking_audit_log (booking_id, action_type, old_status, new_status, changed_by, details)
    VALUES (
      NEW.booking_id,
      IF(NEW.booking_status = 'NO_SHOW' AND OLD.booking_status = 'CONFIRMED',
         'NO_SHOW_SWEPT',
         IF(OLD.booking_status <> NEW.booking_status, 'STATUS_CHANGE', 'MODIFIED')),
      OLD.booking_status,
      NEW.booking_status,
      CURRENT_USER(),
      CONCAT('Updated resource=', NEW.resource_id, ' [', NEW.start_time, ' -> ', NEW.end_time, ']')
    );
  END IF;
END$$

DROP TRIGGER IF EXISTS trg_access_log_after_insert$$
CREATE TRIGGER trg_access_log_after_insert
AFTER INSERT ON access_log
FOR EACH ROW
BEGIN
  UPDATE booking
  SET booking_status = IF(NEW.check_out_time IS NOT NULL, 'COMPLETED', 'CHECKED_IN')
  WHERE booking_id = NEW.booking_id
    AND booking_status IN ('CONFIRMED', 'CHECKED_IN');
END$$

DROP TRIGGER IF EXISTS trg_access_log_after_update$$
CREATE TRIGGER trg_access_log_after_update
AFTER UPDATE ON access_log
FOR EACH ROW
BEGIN
  IF OLD.check_out_time IS NULL AND NEW.check_out_time IS NOT NULL THEN
    UPDATE booking
    SET booking_status = 'COMPLETED'
    WHERE booking_id = NEW.booking_id
      AND booking_status = 'CHECKED_IN';
  END IF;
END$$

-- ----------------------------------------------------------------------------
-- STORED PROCEDURES (ACID Transactions, Pessimistic Locking, Cursor, Star ETL)
-- ----------------------------------------------------------------------------

-- Procedure 1: Atomic Booking Allocation with Pessimistic Row Lock (FOR UPDATE)
DROP PROCEDURE IF EXISTS sp_create_booking$$
CREATE PROCEDURE sp_create_booking(
  IN  p_emp_id         INT UNSIGNED,
  IN  p_resource_id    INT UNSIGNED,
  IN  p_start_time     DATETIME,
  IN  p_end_time       DATETIME,
  IN  p_purpose        VARCHAR(200),
  IN  p_attendee_count SMALLINT UNSIGNED,
  OUT p_booking_id     BIGINT UNSIGNED,
  OUT p_booking_ref    VARCHAR(32),
  OUT p_status_msg     VARCHAR(255)
)
BEGIN
  DECLARE v_res_status   VARCHAR(20);
  DECLARE v_is_bookable  TINYINT(1);
  DECLARE v_overlap_cnt  INT DEFAULT 0;
  DECLARE v_err_msg      TEXT DEFAULT '';

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_err_msg = MESSAGE_TEXT;
    ROLLBACK;
    SET p_booking_id  = NULL;
    SET p_booking_ref = NULL;
    SET p_status_msg  = CONCAT('ROLLBACK: ', COALESCE(v_err_msg, 'Booking transaction aborted'));
    RESIGNAL;
  END;

  IF p_start_time IS NULL OR p_end_time IS NULL OR p_end_time <= p_start_time THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid booking time interval.';
  END IF;

  START TRANSACTION;
  SAVEPOINT sp_before_resource_lock;

  -- Critical concurrency control: acquire exclusive row lock on the parent resource
  -- so two concurrent sessions competing for Desk 102 serialize cleanly.
  SELECT status, is_bookable
  INTO v_res_status, v_is_bookable
  FROM workspace_resource
  WHERE resource_id = p_resource_id
  FOR UPDATE;

  IF v_res_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Workspace resource does not exist.';
  END IF;

  IF v_res_status <> 'ACTIVE' OR v_is_bookable <> 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Workspace resource is unavailable or under maintenance.';
  END IF;

  -- Locking read on existing occupying bookings for this resource
  SELECT COUNT(*)
  INTO v_overlap_cnt
  FROM booking
  WHERE resource_id = p_resource_id
    AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
    AND start_time < p_end_time
    AND end_time   > p_start_time
  FOR UPDATE;

  IF v_overlap_cnt > 0 THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'Conflict detected: resource is already booked in the requested interval.';
  END IF;

  SET p_booking_ref = CONCAT('BK-', DATE_FORMAT(NOW(), '%Y%m%d%H%i%s'), '-', LPAD(FLOOR(RAND() * 9999), 4, '0'));

  INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
  VALUES (p_booking_ref, p_emp_id, p_resource_id, p_start_time, p_end_time, p_purpose, p_attendee_count, 'CONFIRMED');

  SET p_booking_id = LAST_INSERT_ID();
  SET p_status_msg = 'COMMITTED: Booking confirmed atomically.';
  COMMIT;
END$$

-- Procedure 2: Atomic Booking Cancellation with SAVEPOINT
DROP PROCEDURE IF EXISTS sp_cancel_booking$$
CREATE PROCEDURE sp_cancel_booking(
  IN  p_booking_id          BIGINT UNSIGNED,
  IN  p_cancelled_by_emp_id INT UNSIGNED,
  IN  p_reason              VARCHAR(255),
  OUT p_result_msg          VARCHAR(255)
)
BEGIN
  DECLARE v_curr_status VARCHAR(20);
  DECLARE v_err_msg     TEXT DEFAULT '';

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    GET DIAGNOSTICS CONDITION 1 v_err_msg = MESSAGE_TEXT;
    ROLLBACK;
    SET p_result_msg = CONCAT('ROLLBACK: ', COALESCE(v_err_msg, 'Cancellation aborted'));
    RESIGNAL;
  END;

  START TRANSACTION;
  SAVEPOINT sp_before_cancel;

  SELECT booking_status
  INTO v_curr_status
  FROM booking
  WHERE booking_id = p_booking_id
  FOR UPDATE;

  IF v_curr_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Booking not found.';
  END IF;

  IF v_curr_status IN ('CANCELLED', 'COMPLETED') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot cancel a booking that is already CANCELLED or COMPLETED.';
  END IF;

  UPDATE booking
  SET booking_status = 'CANCELLED'
  WHERE booking_id = p_booking_id;

  INSERT INTO cancellation (booking_id, cancelled_by_emp_id, reason)
  VALUES (p_booking_id, p_cancelled_by_emp_id, p_reason);

  SET p_result_msg = 'COMMITTED: Booking cancelled and audit recorded.';
  COMMIT;
END$$

-- Procedure 3: Cursor-Driven Batch Sweep for Overdue Un-Checked-In Bookings (CO3 Cursor)
DROP PROCEDURE IF EXISTS sp_process_noshow_and_checkin_sweep$$
CREATE PROCEDURE sp_process_noshow_and_checkin_sweep(
  IN  p_cutoff_time DATETIME,
  OUT p_swept_count INT
)
BEGIN
  DECLARE v_done       INT DEFAULT 0;
  DECLARE v_booking_id BIGINT UNSIGNED;
  DECLARE cur_overdue CURSOR FOR
    SELECT b.booking_id
    FROM booking b
    LEFT JOIN access_log al ON al.booking_id = b.booking_id
    WHERE b.booking_status = 'CONFIRMED'
      AND b.start_time < p_cutoff_time
      AND al.access_id IS NULL
    FOR UPDATE;
  DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  SET p_swept_count = 0;
  START TRANSACTION;

  OPEN cur_overdue;
  sweep_loop: LOOP
    FETCH cur_overdue INTO v_booking_id;
    IF v_done = 1 THEN
      LEAVE sweep_loop;
    END IF;

    UPDATE booking
    SET booking_status = 'NO_SHOW'
    WHERE booking_id = v_booking_id;

    SET p_swept_count = p_swept_count + 1;
  END LOOP;
  CLOSE cur_overdue;

  COMMIT;
END$$

-- Procedure 4: Idempotent ETL Refresh for CO4 Star Schema (dim_date, dim_resource, fact_utilization)
DROP PROCEDURE IF EXISTS sp_refresh_utilization_mart$$
CREATE PROCEDURE sp_refresh_utilization_mart(
  IN p_from_date DATE,
  IN p_to_date   DATE
)
BEGIN
  DECLARE v_cur_date DATE;
  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  START TRANSACTION;

  -- 1. Populate dim_date for the requested range
  SET v_cur_date = p_from_date;
  WHILE v_cur_date <= p_to_date DO
    INSERT IGNORE INTO dim_date (date_key, full_date, day_of_week, day_name, is_weekend, week_of_year, month_num, year_num)
    VALUES (
      CAST(DATE_FORMAT(v_cur_date, '%Y%m%d') AS UNSIGNED),
      v_cur_date,
      DAYOFWEEK(v_cur_date),
      DAYNAME(v_cur_date),
      IF(DAYOFWEEK(v_cur_date) IN (1, 7), 1, 0),
      WEEK(v_cur_date, 3),
      MONTH(v_cur_date),
      YEAR(v_cur_date)
    );
    SET v_cur_date = DATE_ADD(v_cur_date, INTERVAL 1 DAY);
  END WHILE;

  -- 2. Upsert dim_resource from normalized hierarchy
  INSERT INTO dim_resource (resource_id, resource_code, resource_type, office_code, office_name, floor_number, zone_code, zone_name, capacity)
  SELECT
    wr.resource_id,
    wr.resource_code,
    wr.resource_type,
    o.office_code,
    o.office_name,
    f.floor_number,
    wz.zone_code,
    wz.zone_name,
    COALESCE(r.capacity, 1)
  FROM workspace_resource wr
  JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
  JOIN floor f           ON f.floor_id = wz.floor_id
  JOIN office o          ON o.office_id = f.office_id
  LEFT JOIN room r       ON r.resource_id = wr.resource_id
  ON DUPLICATE KEY UPDATE
    resource_code = VALUES(resource_code),
    office_code   = VALUES(office_code),
    office_name   = VALUES(office_name),
    floor_number  = VALUES(floor_number),
    zone_code     = VALUES(zone_code),
    zone_name     = VALUES(zone_name),
    capacity      = VALUES(capacity);

  -- 3. Upsert daily facts per (date_key, resource_key, dept_id)
  INSERT INTO fact_utilization (
    date_key, resource_key, dept_id,
    total_bookings, completed_bookings, no_show_bookings, cancelled_bookings,
    booked_minutes, actual_occupied_minutes, utilization_pct
  )
  SELECT
    CAST(DATE_FORMAT(DATE(b.start_time), '%Y%m%d') AS UNSIGNED) AS date_key,
    dr.resource_key,
    e.dept_id,
    COUNT(b.booking_id) AS total_bookings,
    SUM(CASE WHEN b.booking_status = 'COMPLETED' THEN 1 ELSE 0 END) AS completed_bookings,
    SUM(CASE WHEN b.booking_status = 'NO_SHOW'   THEN 1 ELSE 0 END) AS no_show_bookings,
    SUM(CASE WHEN b.booking_status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_bookings,
    COALESCE(SUM(
      CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
           THEN TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time) ELSE 0 END
    ), 0) AS booked_minutes,
    COALESCE(SUM(
      CASE WHEN al.access_id IS NOT NULL
           THEN TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time)) ELSE 0 END
    ), 0) AS actual_occupied_minutes,
    ROUND(LEAST((COALESCE(SUM(
      CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
           THEN TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time) ELSE 0 END
    ), 0) / 600.0) * 100.0, 100.00), 2) AS utilization_pct
  FROM booking b
  JOIN employee e      ON e.emp_id = b.emp_id
  JOIN dim_resource dr ON dr.resource_id = b.resource_id
  LEFT JOIN access_log al ON al.booking_id = b.booking_id
  WHERE DATE(b.start_time) BETWEEN p_from_date AND p_to_date
  GROUP BY CAST(DATE_FORMAT(DATE(b.start_time), '%Y%m%d') AS UNSIGNED), dr.resource_key, e.dept_id
  ON DUPLICATE KEY UPDATE
    total_bookings          = VALUES(total_bookings),
    completed_bookings      = VALUES(completed_bookings),
    no_show_bookings        = VALUES(no_show_bookings),
    cancelled_bookings      = VALUES(cancelled_bookings),
    booked_minutes          = VALUES(booked_minutes),
    actual_occupied_minutes = VALUES(actual_occupied_minutes),
    utilization_pct         = VALUES(utilization_pct);

  COMMIT;
END$$

DELIMITER ;

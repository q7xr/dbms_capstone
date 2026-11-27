-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/04_complex_queries.sql
-- Purpose: All 7 Mandatory Section 7 Queries + Comprehensive CO2 SQL Coverage
--          (INNER/OUTER/SELF/CROSS Joins, Subqueries, Set Ops, Views, Windows, CTEs)
-- ============================================================================

USE smart_workspace_db;

-- ----------------------------------------------------------------------------
-- Q1 (Mandatory): Find rooms with capacity >= 20 and available at a given interval
-- Uses: INNER JOIN, Subquery (NOT EXISTS), Stored Function verification
-- ----------------------------------------------------------------------------
SET @req_start = DATE_ADD(CURDATE(), INTERVAL '1 10:00:00' DAY_SECOND);
SET @req_end   = DATE_ADD(CURDATE(), INTERVAL '1 12:00:00' DAY_SECOND);

SELECT
  wr.resource_id,
  wr.resource_code,
  wr.resource_name,
  o.office_name,
  f.floor_number,
  wz.zone_name,
  r.room_category,
  r.capacity,
  COALESCE(GROUP_CONCAT(a.amenity_name ORDER BY a.amenity_name SEPARATOR ', '), 'Standard') AS amenities
FROM workspace_resource wr
JOIN room r            ON r.resource_id = wr.resource_id
JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
JOIN floor f           ON f.floor_id = wz.floor_id
JOIN office o          ON o.office_id = f.office_id
LEFT JOIN resource_amenity ra ON ra.resource_id = wr.resource_id
LEFT JOIN amenity a           ON a.amenity_id = ra.amenity_id
WHERE wr.resource_type = 'ROOM'
  AND wr.status = 'ACTIVE'
  AND wr.is_bookable = 1
  AND r.capacity >= 20
  AND NOT EXISTS (
    SELECT 1
    FROM booking b
    WHERE b.resource_id = wr.resource_id
      AND b.booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
      AND b.start_time < @req_end
      AND b.end_time   > @req_start
  )
GROUP BY wr.resource_id, wr.resource_code, wr.resource_name,
         o.office_name, f.floor_number, wz.zone_name, r.room_category, r.capacity
ORDER BY r.capacity DESC, wr.resource_code;

-- ----------------------------------------------------------------------------
-- Q2 (Mandatory): Find peak booking hours
-- Uses: Aggregation + Window Functions (RANK, percentage of total)
-- ----------------------------------------------------------------------------
WITH hourly_demand AS (
  SELECT
    HOUR(start_time) AS booking_hour,
    COUNT(*) AS total_bookings,
    SUM(TIMESTAMPDIFF(MINUTE, start_time, end_time)) AS total_booked_minutes
  FROM booking
  WHERE booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
  GROUP BY HOUR(start_time)
)
SELECT
  LPAD(booking_hour, 2, '0') AS hour_of_day,
  total_bookings,
  total_booked_minutes,
  ROUND((total_bookings * 100.0) / SUM(total_bookings) OVER (), 2) AS share_pct,
  RANK() OVER (ORDER BY total_bookings DESC, total_booked_minutes DESC) AS demand_rank
FROM hourly_demand
ORDER BY demand_rank, booking_hour;

-- ----------------------------------------------------------------------------
-- Q3 (Mandatory): Rank zones by utilization
-- Uses: LEFT OUTER JOIN + CTE + DENSE_RANK / RANK Window Functions
-- ----------------------------------------------------------------------------
WITH zone_metrics AS (
  SELECT
    o.office_code,
    wz.zone_id,
    wz.zone_code,
    wz.zone_name,
    wz.zone_category,
    COUNT(DISTINCT wr.resource_id) AS resource_count,
    COUNT(b.booking_id) AS occupying_bookings,
    COALESCE(SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)), 0) AS total_booked_minutes,
    COALESCE(SUM(TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time))), 0) AS total_occupied_minutes
  FROM workspace_zone wz
  JOIN floor f  ON f.floor_id = wz.floor_id
  JOIN office o ON o.office_id = f.office_id
  LEFT JOIN workspace_resource wr ON wr.zone_id = wz.zone_id AND wr.status = 'ACTIVE'
  LEFT JOIN booking b ON b.resource_id = wr.resource_id
                     AND b.booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
  LEFT JOIN access_log al ON al.booking_id = b.booking_id
  GROUP BY o.office_code, wz.zone_id, wz.zone_code, wz.zone_name, wz.zone_category
)
SELECT
  office_code,
  zone_code,
  zone_name,
  zone_category,
  resource_count,
  occupying_bookings,
  ROUND(total_booked_minutes / 60.0, 2) AS booked_hours,
  ROUND(total_occupied_minutes / 60.0, 2) AS actual_occupied_hours,
  ROUND(total_booked_minutes / NULLIF(resource_count * 60.0, 0), 2) AS avg_booked_hours_per_resource,
  DENSE_RANK() OVER (ORDER BY total_booked_minutes DESC) AS utilization_rank
FROM zone_metrics
ORDER BY utilization_rank, zone_code;

-- ----------------------------------------------------------------------------
-- Q4 (Mandatory): Find employees with reservations but no check-in
-- Uses: LEFT JOIN + NOT EXISTS + Set Operation (EXCEPT)
-- ----------------------------------------------------------------------------
SELECT
  e.emp_id,
  e.emp_code,
  e.full_name,
  d.dept_name,
  COUNT(b.booking_id) AS unchecked_reservations,
  SUM(CASE WHEN b.booking_status = 'NO_SHOW' THEN 1 ELSE 0 END) AS no_show_count,
  MAX(b.start_time) AS latest_reservation_time
FROM employee e
JOIN department d ON d.dept_id = e.dept_id
JOIN booking b    ON b.emp_id = e.emp_id
LEFT JOIN access_log al ON al.booking_id = b.booking_id
WHERE b.booking_status IN ('NO_SHOW', 'CONFIRMED')
  AND al.access_id IS NULL
  AND b.start_time <= NOW()
GROUP BY e.emp_id, e.emp_code, e.full_name, d.dept_name
ORDER BY unchecked_reservations DESC, e.emp_code;

-- Set-operation equivalent (MySQL 8.0.31+ native EXCEPT):
-- Employees who have bookings EXCEPT employees who have at least one access_log check-in
SELECT DISTINCT b.emp_id FROM booking b WHERE b.booking_status <> 'CANCELLED'
EXCEPT
SELECT DISTINCT al.emp_id FROM access_log al;

-- ----------------------------------------------------------------------------
-- Q5 (Mandatory): Find resources whose utilization is below average
-- Uses: CTE + Scalar Subquery comparing against overall AVG
-- ----------------------------------------------------------------------------
WITH resource_usage AS (
  SELECT
    wr.resource_id,
    wr.resource_code,
    wr.resource_name,
    wr.resource_type,
    wz.zone_code,
    COALESCE(SUM(
      CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
           THEN TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time) ELSE 0 END
    ), 0) AS booked_minutes
  FROM workspace_resource wr
  JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
  LEFT JOIN booking b    ON b.resource_id = wr.resource_id
  WHERE wr.status = 'ACTIVE'
  GROUP BY wr.resource_id, wr.resource_code, wr.resource_name, wr.resource_type, wz.zone_code
)
SELECT
  resource_id,
  resource_code,
  resource_name,
  resource_type,
  zone_code,
  ROUND(booked_minutes / 60.0, 2) AS booked_hours,
  ROUND((SELECT AVG(booked_minutes) FROM resource_usage) / 60.0, 2) AS fleet_avg_booked_hours
FROM resource_usage
WHERE booked_minutes < (SELECT AVG(booked_minutes) FROM resource_usage)
ORDER BY booked_minutes ASC, resource_code;

-- ----------------------------------------------------------------------------
-- Q6 (Mandatory): CTEs for daily & weekly occupancy + 7-day rolling window
-- Uses: Multi-CTE + Window Frame (ROWS BETWEEN 6 PRECEDING AND CURRENT ROW)
-- ----------------------------------------------------------------------------
WITH daily_occupancy AS (
  SELECT
    DATE(b.start_time) AS booking_date,
    YEARWEEK(b.start_time, 3) AS iso_year_week,
    COUNT(b.booking_id) AS bookings_count,
    ROUND(SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)) / 60.0, 2) AS booked_hours,
    ROUND(COALESCE(SUM(TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time))), 0) / 60.0, 2) AS actual_hours
  FROM booking b
  LEFT JOIN access_log al ON al.booking_id = b.booking_id
  WHERE b.booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
  GROUP BY DATE(b.start_time), YEARWEEK(b.start_time, 3)
),
weekly_totals AS (
  SELECT
    iso_year_week,
    SUM(bookings_count) AS weekly_bookings,
    SUM(booked_hours) AS weekly_booked_hours
  FROM daily_occupancy
  GROUP BY iso_year_week
)
SELECT
  d.booking_date,
  d.iso_year_week,
  d.bookings_count,
  d.booked_hours,
  d.actual_hours,
  ROUND(AVG(d.booked_hours) OVER (ORDER BY d.booking_date ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS rolling_7d_avg_hours,
  w.weekly_bookings,
  w.weekly_booked_hours
FROM daily_occupancy d
JOIN weekly_totals w ON w.iso_year_week = d.iso_year_week
ORDER BY d.booking_date DESC
LIMIT 21;

-- ----------------------------------------------------------------------------
-- Q7 (Mandatory): Use the view for current availability
-- ----------------------------------------------------------------------------
SELECT
  office_code,
  floor_number,
  zone_name,
  resource_code,
  resource_name,
  resource_type,
  capacity,
  amenities,
  live_availability_status
FROM vw_current_resource_availability
ORDER BY office_code, floor_number, resource_code;

-- ----------------------------------------------------------------------------
-- Q8 (Extra CO2 Coverage): SELF JOIN, CROSS JOIN, RIGHT OUTER JOIN, UNION, INTERSECT
-- ----------------------------------------------------------------------------
-- 8a. SELF JOIN: Employee reporting hierarchy + booking counts
SELECT
  e.emp_code,
  e.full_name AS employee_name,
  e.emp_role,
  COALESCE(m.full_name, 'Executive Top-Level') AS manager_name,
  COUNT(b.booking_id) AS bookings_made
FROM employee e
LEFT JOIN employee m ON m.emp_id = e.manager_id
LEFT JOIN booking b  ON b.emp_id = e.emp_id
GROUP BY e.emp_id, e.emp_code, e.full_name, e.emp_role, m.full_name
ORDER BY e.emp_id
LIMIT 15;

-- 8b. CROSS JOIN: Office x Resource Type utilization capacity matrix
SELECT
  o.office_code,
  rt.resource_type,
  COUNT(wr.resource_id) AS total_assets
FROM office o
CROSS JOIN (SELECT 'DESK' AS resource_type UNION ALL SELECT 'ROOM') rt
LEFT JOIN floor f ON f.office_id = o.office_id
LEFT JOIN workspace_zone wz ON wz.floor_id = f.floor_id
LEFT JOIN workspace_resource wr ON wr.zone_id = wz.zone_id AND wr.resource_type = rt.resource_type
GROUP BY o.office_code, rt.resource_type
ORDER BY o.office_code, rt.resource_type;

-- 8c. RIGHT OUTER JOIN: Ensure all amenities appear even if unassigned
SELECT
  a.amenity_code,
  a.amenity_name,
  COUNT(ra.resource_id) AS assigned_resources
FROM resource_amenity ra
RIGHT JOIN amenity a ON a.amenity_id = ra.amenity_id
GROUP BY a.amenity_id, a.amenity_code, a.amenity_name
ORDER BY assigned_resources DESC, a.amenity_code;

-- 8d. INTERSECT: Employees who both booked a Room AND a Desk
SELECT DISTINCT b.emp_id
FROM booking b
JOIN workspace_resource wr ON wr.resource_id = b.resource_id
WHERE wr.resource_type = 'ROOM'
INTERSECT
SELECT DISTINCT b.emp_id
FROM booking b
JOIN workspace_resource wr ON wr.resource_id = b.resource_id
WHERE wr.resource_type = 'DESK';

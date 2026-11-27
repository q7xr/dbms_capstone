-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/05_explain_optimization.sql
-- Purpose: Demonstrate Query Optimization & Index Impact via EXPLAIN (Before/After)
-- ============================================================================

USE smart_workspace_db;

-- Query Under Test: Overlap check on a specific resource and time window
-- (Executed thousands of times daily during booking search and conflict checks)

-- 1. BEFORE INDEXING (Simulated full table / non-indexed scan via IGNORE INDEX)
EXPLAIN
SELECT booking_id, booking_ref, emp_id, start_time, end_time, booking_status
FROM booking IGNORE INDEX (idx_booking_resource_time, idx_booking_time_status)
WHERE resource_id = 2
  AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
  AND start_time < DATE_ADD(CURDATE(), INTERVAL '1 13:00:00' DAY_SECOND)
  AND end_time   > DATE_ADD(CURDATE(), INTERVAL '1 11:00:00' DAY_SECOND);

-- 2. AFTER INDEXING (Uses composite index idx_booking_resource_time)
EXPLAIN
SELECT booking_id, booking_ref, emp_id, start_time, end_time, booking_status
FROM booking
WHERE resource_id = 2
  AND booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
  AND start_time < DATE_ADD(CURDATE(), INTERVAL '1 13:00:00' DAY_SECOND)
  AND end_time   > DATE_ADD(CURDATE(), INTERVAL '1 11:00:00' DAY_SECOND);

-- 3. BEFORE vs AFTER on Room Capacity >= 20 Availability Filter
EXPLAIN
SELECT wr.resource_id, wr.resource_code, r.capacity
FROM workspace_resource wr
JOIN room r IGNORE INDEX (idx_room_capacity) ON r.resource_id = wr.resource_id
WHERE r.capacity >= 20 AND wr.status = 'ACTIVE';

EXPLAIN
SELECT wr.resource_id, wr.resource_code, r.capacity
FROM workspace_resource wr
JOIN room r ON r.resource_id = wr.resource_id
WHERE r.capacity >= 20 AND wr.status = 'ACTIVE';

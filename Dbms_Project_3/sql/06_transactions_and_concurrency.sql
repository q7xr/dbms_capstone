-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/06_transactions_and_concurrency.sql
-- Purpose: 3 ACID / COMMIT / ROLLBACK / SAVEPOINT Scenarios +
--          Two-Session Concurrency Playbook (Desk 102 A:10-12 vs B:11-13) & Deadlocks
-- ============================================================================

USE smart_workspace_db;

-- ============================================================================
-- SCENARIO 1: Atomic Booking Commit vs Rollback on Conflict
-- ============================================================================
-- Valid call commits atomically:
-- CALL sp_create_booking(1, 2, '2026-12-20 09:00:00', '2026-12-20 11:00:00', 'Sprint Planning', 1, @bid, @bref, @msg);
-- Conflicting call rolls back cleanly inside sp_create_booking handler:
-- CALL sp_create_booking(2, 2, '2026-12-20 10:00:00', '2026-12-20 12:00:00', 'Overlap Test', 1, @bid2, @bref2, @msg2);

-- ============================================================================
-- SCENARIO 2: SAVEPOINT Partial Rollback in Multi-Resource Booking Workflow
-- ============================================================================
START TRANSACTION;
  -- Step 1: Reserve primary Desk (succeeds)
  INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
  VALUES ('BK-SP-DEMO-1', 1, 2, '2026-12-22 10:00:00', '2026-12-22 12:00:00', 'Primary Desk Work', 1, 'CONFIRMED');

  SAVEPOINT sp_after_primary_desk;

  -- Step 2: Attempt to reserve Desk with invalid attendee_count=5 (would fail trigger)
  -- In application/procedure flow, upon error we execute:
  ROLLBACK TO SAVEPOINT sp_after_primary_desk;

  -- Step 3: Commit only the valid primary reservation (or roll back in demo cleanup)
ROLLBACK; -- (Demo script rolls back at end to keep seed data clean; tests verify partial commit!)

-- ============================================================================
-- SCENARIO 3: Atomic Cancellation + Audit Trail (sp_cancel_booking)
-- ============================================================================
-- Transitions booking_status='CANCELLED' and inserts into cancellation in one ACID unit.

-- ============================================================================
-- MANDATORY TWO-SESSION CONCURRENCY TEST (Section 8)
-- "Desk 102 cannot be assigned to A from 10:00-12:00 and B from 11:00-13:00"
--
-- SESSION 1 (Employee A):
--   SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
--   START TRANSACTION;
--   SELECT status, is_bookable FROM workspace_resource WHERE resource_code = 'DESK-102' FOR UPDATE;
--   -- (Session 1 now holds exclusive X-lock on DESK-102)
--   -- Checks overlap -> 0 conflicts
--   INSERT INTO booking (...) VALUES (..., '10:00:00', '12:00:00', ...);
--   -- Wait 2 seconds before COMMIT while Session 2 executes...
--   COMMIT;
--
-- SESSION 2 (Employee B, executed concurrently before Session 1 commits):
--   SET TRANSACTION ISOLATION LEVEL REPEATABLE READ;
--   START TRANSACTION;
--   SELECT status, is_bookable FROM workspace_resource WHERE resource_code = 'DESK-102' FOR UPDATE;
--   -- BLOCKS until Session 1 COMMITs!
--   -- Upon wakeup, InnoDB locking read sees Session 1's committed row for 10:00-12:00!
--   SELECT COUNT(*) FROM booking WHERE resource_id = @desk102_id
--     AND booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
--     AND start_time < '2026-12-15 13:00:00' AND end_time > '2026-12-15 11:00:00' FOR UPDATE;
--   -- Returns 1 -> Session 2 ROLLBACKs with conflict error!
--
-- DEADLOCK SCENARIO & PREVENTION:
--   If Session 1 locks resource 102 then requests resource 201 while Session 2 locks
--   resource 201 then requests resource 102, InnoDB detects a wait-for cycle and throws
--   ERROR 1213 (40001): Deadlock found when trying to get lock.
--   Prevention: Canonical lock ordering (always lock resource_id in ASC order) + bounded retry.
-- ============================================================================

# Phase 1 — Requirement Analysis & Business Rules

**Project:** Smart Office Seat & Co-working Space Allocation System (DBMS Capstone Project 3)  
**Course:** Database Management Systems (ETCCMS304) — Units 1–4 (CO1–CO4)

---

## 1. Problem Statement
Modern hybrid organizations operate multi-city, multi-floor flexible offices containing hot desks, dedicated desks, standing desks, meeting rooms, cabins, and shared collaboration zones. Employees need to reserve specific workspaces for bounded time intervals, facility managers need to track room capacities and equipment amenities, security personnel need verifiable check-in/check-out records, and management requires accurate utilization analytics. Without a centralized, ACID-compliant transactional database backed by concurrency controls and flexible hardware/telemetry metadata, resources suffer from double-booking race conditions, ghost bookings (reserved but never occupied), opaque occupancy history, and fragmented facility configurations.

---

## 2. Objectives & Scope
1. **Centralized Resource Allocation:** Model the complete physical hierarchy (`Office -> Floor -> Zone -> Workspace Resource`) with specialization into `Desk` and `Room` entities.
2. **Conflict-Free Reservations:** Guarantee zero overlapping active bookings on any resource (`start_time < existing_end AND end_time > existing_start`) across concurrent database sessions.
3. **Attendance & Access Lifecycle:** Track reservation states (`CONFIRMED -> CHECKED_IN -> COMPLETED`, `CANCELLED`, `NO_SHOW`) via verifiable check-in/check-out access logs and automated no-show sweeps.
4. **Capacity & Amenity Governance:** Enforce room seating capacities, desk single-occupant limits, and M:N equipment/amenity mappings.
5. **Utilization Intelligence (OLTP + Star Schema + NoSQL):** Measure peak hours, zone utilization rankings, below-average resources, daily/weekly rolling occupancy, and cross-store sensor reconciliation ("ghost bookings").
6. **Enterprise Integrity & Security:** Enforce least-privilege RBAC across 4 operational roles, audit all booking transitions via triggers, and eliminate SQL injection via parameterized prepared statements.

---

## 3. Stakeholders & Users
| Stakeholder | Responsibilities & Database Interactions |
|---|---|
| **Employees** | Search available desks/rooms by interval, capacity, and amenities; create and cancel their own bookings; check in/out. |
| **Facility Managers** | Manage offices, floors, zones, desks, rooms, and amenity catalogs; maintain MongoDB hardware/layout metadata; inspect utilization reports & refresh the analytics mart. |
| **Office Administrators** | Oversee employee directories, department hierarchies, override/audit bookings, manage system policies and role assignments. |
| **Security Staff** | Verify physical/badge check-in and check-out events in `access_log`; inspect active occupancy and unverified reservations. |
| **Management** | Consume executive KPIs, zone utilization rankings, peak-hour heatmaps, ghost-booking loss metrics, and below-average asset reports. |

---

## 4. Functional & Non-Functional Requirements

### Functional Requirements
- **FR-1 (Employee & Hierarchy Management):** Maintain employee profiles, departments, reporting managers (`manager_id`), badge numbers, and active status.
- **FR-2 (Spatial & Resource Modeling):** Manage offices, floors, zones, and specialized workspace resources (Desks and Rooms) with status (`ACTIVE`, `MAINTENANCE`, `RETIRED`).
- **FR-3 (Amenity & Rich Metadata Mapping):** Map standardized amenities in MySQL (`resource_amenity`) and store polymorphic hardware specs, floorplan coordinates, and IoT sensor telemetry in MongoDB.
- **FR-4 (Atomic Reservation & Overlap Prevention):** Allow booking an available resource for `[start_time, end_time)` atomically; reject overlapping active bookings even under concurrent requests.
- **FR-5 (Cancellation & Audit Trail):** Record formal cancellation reasons and actors atomically while preserving historical audit logs.
- **FR-6 (Check-In / Check-Out & No-Show Sweep):** Record badge/QR/app check-ins and check-outs; automatically flag overdue un-checked-in bookings as `NO_SHOW`.
- **FR-7 (Analytical Reporting):** Answer all 7 core analytical queries (rooms capacity >= 20 available at interval, peak hours, zone utilization rank, reservations without check-in, below-average resources, daily/weekly CTEs, current availability view) plus Star Schema aggregations.

### Non-Functional Requirements
- **NFR-1 (ACID & Concurrency Safety):** Pessimistic row-level locking (`SELECT ... FOR UPDATE`) + trigger defense-in-depth; zero double-bookings under concurrent load.
- **NFR-2 (Query Performance):** Composite indexes on `(resource_id, booking_status, start_time, end_time)` and `(emp_id, start_time, booking_status)` verified via `EXPLAIN`.
- **NFR-3 (Security):** MySQL 8.0 RBAC roles (`role_employee`, `role_facility_mgr`, `role_security_staff`, `role_office_admin`) and 100% parameterized queries.
- **NFR-4 (Deployment Portability):** Environment-driven configuration (`.env`), idempotent ordered initialization, and health checks.

---

## 5. Business Rules (Mapped Directly to Schema & Advanced DBMS Features)
| Rule ID | Business Rule | Enforced By |
|---|---|---|
| **BR-1** | Every booking must have `start_time < end_time` and `attendee_count >= 1`. | `CHECK` constraints on `booking` + `trg_booking_before_insert` |
| **BR-2** | A `DESK` accommodates at most `1` attendee; a `ROOM` accommodates `1 <= attendee_count <= room.capacity`. | `trg_booking_before_insert` & `trg_booking_before_update` |
| **BR-3** | A resource in `MAINTENANCE` or `RETIRED` status (or `is_bookable = 0`) cannot be booked. | `sp_create_booking` + `trg_booking_before_insert` + `fn_is_resource_available` |
| **BR-4** | No two bookings with occupying status (`CONFIRMED`, `CHECKED_IN`, `COMPLETED`) for the same `resource_id` may overlap: `existing.start_time < new.end_time AND existing.end_time > new.start_time`. | `sp_create_booking` (`FOR UPDATE` row lock on `workspace_resource`) + `trg_booking_before_insert/update` |
| **BR-5** | Every `DESK` belongs exclusively to a supertype `WORKSPACE_RESOURCE` with `resource_type = 'DESK'`; every `ROOM` belongs exclusively to `'ROOM'` (disjoint total specialization). | Composite `UNIQUE (resource_id, resource_type)` + composite FK + `CHECK` on subtype tables |
| **BR-6** | Cancelling a booking must atomically mark `booking_status = 'CANCELLED'` and record a `cancellation` row; `COMPLETED` bookings cannot be cancelled. | `sp_cancel_booking` (transaction + `SAVEPOINT`) + `CHECK`/trigger guard |
| **BR-7** | Recording a check-in in `access_log` automatically transitions the booking to `CHECKED_IN`; recording `check_out_time` transitions it to `COMPLETED`. | `trg_access_log_after_insert` & `trg_access_log_after_update` |
| **BR-8** | Confirmed bookings with no check-in after a configurable grace period (e.g., 15 minutes past `start_time`) are swept to `NO_SHOW`. | `sp_process_noshow_and_checkin_sweep` (cursor-based batch sweep) |
| **BR-9** | Every insert/status change on `booking` must leave an immutable trail in `booking_audit_log`. | `trg_booking_after_insert_audit` & `trg_booking_after_update_audit` |
| **BR-10** | Inactive employees (`is_active = 0`) cannot create new bookings. | `sp_create_booking` & `trg_booking_before_insert` |

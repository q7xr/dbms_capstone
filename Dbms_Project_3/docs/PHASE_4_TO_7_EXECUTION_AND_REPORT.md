# Phases 4–7 — SQL/NoSQL Implementation, Concurrency, Security & Verification

## Phase 4 — SQL Implementation & Query Optimization
- **DDL & Constraints:** [01_schema_ddl.sql](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/sql/01_schema_ddl.sql) defines 14 BCNF OLTP tables + 3 CO4 Star Schema tables (`dim_date`, `dim_resource`, `fact_utilization`) using InnoDB, `CHECK` constraints, `UNIQUE` candidate keys, cascading/restrictive foreign keys, and composite subtype FKs (`workspace_resource -> desk/room`).
- **Complex SQL Coverage:** [04_complex_queries.sql](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/sql/04_complex_queries.sql) implements all 7 mandatory Section 7 queries plus `SELF JOIN`, `CROSS JOIN`, `RIGHT OUTER JOIN`, `UNION ALL`, `INTERSECT`, and `EXCEPT`.
- **Views, Functions, Triggers, Procedures (incl. Cursor & ETL):** [02_programmability.sql](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/sql/02_programmability.sql) defines:
  - 3 Views: `vw_current_resource_availability`, `vw_resource_utilization_summary`, `vw_employee_booking_compliance`
  - 2 Functions: `fn_is_resource_available`, `fn_resource_utilization_pct`
  - 6 Triggers: `trg_booking_before_insert`, `trg_booking_before_update`, `trg_booking_after_insert_audit`, `trg_booking_after_update_audit`, `trg_access_log_after_insert`, `trg_access_log_after_update`
  - 4 Stored Procedures: `sp_create_booking`, `sp_cancel_booking`, `sp_process_noshow_and_checkin_sweep` (uses explicit `CURSOR`), `sp_refresh_utilization_mart` (Star Schema ETL)
- **Index Optimization (`EXPLAIN`):** [05_explain_optimization.sql](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/sql/05_explain_optimization.sql) compares `IGNORE INDEX` full table scans (`type: ALL`) against `idx_booking_resource_time` (`type: ref/range`) and `idx_room_capacity`.

---

## Phase 5 — Transactions, Concurrency Control & Security

### Two-Session Concurrency Scenario (`DESK-102`: A `10:00–12:00` vs B `11:00–13:00`)
Why naive `SELECT` + `INSERT` fails under `REPEATABLE READ`:
In InnoDB, a plain `SELECT` executes a non-locking consistent snapshot read. If Session A and Session B both run a plain `SELECT` before either commits, both observe zero conflicts and both insert overlapping bookings (a write-skew / phantom double-booking).

**Implemented Prevention Strategy:**
1. Both sessions run inside an explicit transaction (`sp_create_booking` / [bookingService.js](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/src/services/bookingService.js)).
2. Both execute `SELECT status, is_bookable FROM workspace_resource WHERE resource_id = ? FOR UPDATE`, acquiring an exclusive **X-lock** on the parent `DESK-102` row.
3. Session 1 holds the lock, sees 0 conflicts, inserts `10:00–12:00`, and `COMMIT`s.
4. Session 2 blocks on the `FOR UPDATE` lock until Session 1 commits, then performs a locking read (`SELECT COUNT(*) ... FOR UPDATE`) which reads the latest committed version even under `REPEATABLE READ`, detects the `10:00–12:00` overlap against `11:00–13:00`, and executes `ROLLBACK`.
5. `trg_booking_before_insert` provides defense-in-depth at the storage engine boundary.

### Deadlock Possibility & Mitigation
- **How a Deadlock Occurs:** If Session 1 locks `resource_id = 1` then requests `resource_id = 2` while Session 2 locks `resource_id = 2` then requests `resource_id = 1`, InnoDB detects a circular wait-for graph and aborts one victim with `ER_LOCK_DEADLOCK` (errno `1213`, SQLSTATE `40001`).
- **Prevention & Handling:** Always acquire multi-resource locks in canonical ascending `resource_id` order (`ORDER BY resource_id ASC`), keep transactions short, and implement bounded retry on `40001` / `1213`.

### RBAC & SQL-Injection Prevention
- **RBAC ([07_rbac_security.sql](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/sql/07_rbac_security.sql)):** 4 least-privilege MySQL 8.0 roles (`role_employee`, `role_facility_mgr`, `role_security_staff`, `role_office_admin`) mapped to dedicated accounts.
- **SQL-Injection Prevention:** All queries in `src/services/*` use `mysql2` prepared-statement `?` placeholders (`pool.query(sql, params)`), neutralizing payloads like `' OR '1'='1` and `'; DROP TABLE booking; --`.

---

## Phase 6 — CO4 MongoDB Extension & Polyglot Justification

| Concern | MySQL (System of Record) | MongoDB (CO4 Document & Telemetry Store) |
|---|---|---|
| **Data Profile** | Structured entities, FKs, capacities, time intervals, audit trail, star mart | Polymorphic hardware specs, floorplan coordinates `{x, y}`, nested maintenance logs, IoT sensor readings |
| **Consistency Model** | Strict ACID (`REPEATABLE READ` + `FOR UPDATE`) for zero double-bookings | Flexible schema (`$jsonSchema` validation) with high-throughput sensor/metadata writes |
| **Why Not Put All in MySQL?** | Requires sparse nullable columns or complex EAV joins for diverse desk/room hardware attributes | Native nested documents and arrays (`ergonomicTags`, `maintenanceHistory[]`) evolve with zero `ALTER TABLE` downtime |
| **Cross-Store Integration** | Joined in [analyticsService.js](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/src/services/analyticsService.js) via `resource_code` to flag **Potential Ghost Bookings** (booked in MySQL, empty on MongoDB PIR sensor) and **Unbooked Walk-ins**. |

---

## Phase 7 — Verification Matrix
- `npm run setup` — Idempotent MySQL DDL, programmability, seed (500+ rows), RBAC provisioning, Star Mart ETL, and MongoDB setup/seed.
- `npm run verify:concurrency` — Live 2-session `DESK-102` conflict proof + live InnoDB `ER_LOCK_DEADLOCK` demonstration.
- `npm run verify:security` — Live 4-role RBAC enforcement check + SQL-injection payload tests.
- `npm run verify:all` — Full health, `EXPLAIN` index check, Q1–Q7 analytical queries, MongoDB aggregations, concurrency, and RBAC summary.
- `npm test` — Automated integration test suite (`node --test`) with isolated cleanup preserving seeded demo records.

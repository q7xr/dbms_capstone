# Phase 2 — Conceptual Design (ER / EER Model)

## 1. Derivation Beyond the Suggested Entity List
Rather than blindly copying the 11 suggested tables from the brief, the conceptual model was refined from functional dependencies and business rules:
1. **EER Specialization (`WORKSPACE_RESOURCE` -> `DESK` / `ROOM`):** In the naive table list, `RESOURCE_AMENITY`, `BOOKING`, and `ACCESS_LOG` would require dual nullable foreign keys (`desk_id`, `room_id`). Introducing `WORKSPACE_RESOURCE` as a **total, disjoint specialization supertype** (`d`, double line to supertype) gives every allocatable resource a single unified `resource_id`, guaranteeing clean foreign keys in `BOOKING`, `RESOURCE_AMENITY`, and `ACCESS_LOG` while preserving subtype-specific attributes (`desk_type`, `has_docking_station` vs. `room_category`, `capacity`, `requires_approval`).
2. **Department Extraction (`DEPARTMENT`):** Separating `DEPARTMENT(dept_id, dept_code, dept_name, cost_center)` from `EMPLOYEE` eliminates transitive dependencies (`emp_id -> dept_id -> dept_name, cost_center`).
3. **Self-Referencing Reporting Hierarchy (`EMPLOYEE.manager_id`):** Models organizational supervision cleanly and enables self-joins for management oversight.
4. **Immutable Audit Trail (`BOOKING_AUDIT_LOG`):** Weak/log entity capturing trigger-driven state transitions on bookings.
5. **Analytical Star Schema (CO4 / CO1):** `DIM_DATE`, `DIM_RESOURCE`, and `FACT_UTILIZATION` capture aggregated daily resource occupancy metrics.

---

## 2. EER Diagram (Conceptual & Specialization Hierarchy)

```mermaid
erDiagram
    DEPARTMENT ||--o{ EMPLOYEE : "employs (1:N)"
    EMPLOYEE ||--o{ EMPLOYEE : "manages / reports_to (1:N recursive)"
    OFFICE ||--|{ FLOOR : "contains (1:N, total)"
    FLOOR ||--|{ WORKSPACE_ZONE : "partitioned_into (1:N, total)"
    WORKSPACE_ZONE ||--o{ WORKSPACE_RESOURCE : "hosts (1:N)"

    WORKSPACE_RESOURCE ||--o| DESK : "specializes_to [disjoint, total]"
    WORKSPACE_RESOURCE ||--o| ROOM : "specializes_to [disjoint, total]"

    WORKSPACE_RESOURCE ||--o{ RESOURCE_AMENITY : "has (1:N)"
    AMENITY ||--o{ RESOURCE_AMENITY : "assigned_to (1:N)"

    EMPLOYEE ||--o{ BOOKING : "makes (1:N)"
    WORKSPACE_RESOURCE ||--o{ BOOKING : "reserved_by (1:N)"

    BOOKING ||--o| CANCELLATION : "cancelled_via (1:0..1)"
    EMPLOYEE ||--o{ CANCELLATION : "cancelled_by (1:N)"

    BOOKING ||--o{ ACCESS_LOG : "verified_by (1:N)"
    EMPLOYEE ||--o{ ACCESS_LOG : "enters_via (1:N)"
    WORKSPACE_RESOURCE ||--o{ ACCESS_LOG : "accessed_at (1:N)"

    BOOKING ||--o{ BOOKING_AUDIT_LOG : "audits (1:N)"
```

---

## 3. Cardinality & Participation Constraints

| Relationship | Cardinality | Participation (Min, Max) | Justification |
|---|---|---|---|
| `DEPARTMENT` — `EMPLOYEE` | 1 : N | Dept: (0, N), Emp: (1, 1) | Every employee belongs to exactly one department; a new department may initially have 0 employees. |
| `EMPLOYEE` — `EMPLOYEE` (`manager_id`) | 1 : N (Recursive) | Manager: (0, N), Reportee: (0, 1) | Top executives have `NULL` `manager_id`; employees report to at most one manager. |
| `OFFICE` — `FLOOR` | 1 : N (Identifying-like) | Office: (1, N), Floor: (1, 1) | Every floor must belong to an office; an active office has at least one floor. |
| `FLOOR` — `WORKSPACE_ZONE` | 1 : N | Floor: (1, N), Zone: (1, 1) | Every zone exists on a specific floor; a floor contains one or more zones. |
| `WORKSPACE_ZONE` — `WORKSPACE_RESOURCE` | 1 : N | Zone: (0, N), Resource: (1, 1) | Every desk or room sits in one workspace zone. |
| `WORKSPACE_RESOURCE` -> `DESK` / `ROOM` | 1 : 1 (Disjoint, Total) | Supertype: (1, 1) across union; Subtype: (1, 1) | Every `WORKSPACE_RESOURCE` must be either a `DESK` or a `ROOM`, never both and never neither. |
| `WORKSPACE_RESOURCE` — `AMENITY` (via `RESOURCE_AMENITY`) | M : N | Resource: (0, N), Amenity: (0, N) | Resources have multiple amenities with quantities; amenities appear across many resources. |
| `EMPLOYEE` — `BOOKING` | 1 : N | Emp: (0, N), Booking: (1, 1) | Every booking is owned by one employee; an employee can make many bookings. |
| `WORKSPACE_RESOURCE` — `BOOKING` | 1 : N | Resource: (0, N), Booking: (1, 1) | Every booking reserves one resource; a resource accumulates many non-overlapping bookings over time. |
| `BOOKING` — `CANCELLATION` | 1 : 0..1 | Booking: (0, 1), Cancellation: (1, 1) | A booking has at most one cancellation record; a cancellation cannot exist without a booking. |
| `BOOKING` — `ACCESS_LOG` | 1 : N | Booking: (0, N), AccessLog: (1, 1) | A booking may have 0 (no-show/upcoming) or 1+ check-in/out badge events. |

---

## 4. Analytical Star Schema (CO1 / CO4)

```mermaid
erDiagram
    DIM_DATE ||--o{ FACT_UTILIZATION : "date_key"
    DIM_RESOURCE ||--o{ FACT_UTILIZATION : "resource_key"
    DEPARTMENT ||--o{ FACT_UTILIZATION : "dept_id"
```

This star schema separates slowly changing resource/calendar dimensions from daily aggregated utilization facts (`booked_minutes`, `actual_occupied_minutes`, `utilization_pct`, `no_show_bookings`) populated idempotently via `sp_refresh_utilization_mart`.

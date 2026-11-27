# Phase 3 — Relational Schema, Functional Dependencies & Normalization

## 1. Relational Schema Mapping (17 Tables)

### OLTP Normalized Relations (14 Tables)
1. `department` (**`dept_id`**, `dept_code` [CK], `dept_name` [CK], `cost_center`)
2. `employee` (**`emp_id`**, `emp_code` [CK], `full_name`, `email` [CK], `dept_id` [FK -> `department`], `manager_id` [FK -> `employee`], `emp_role`, `badge_number` [CK], `is_active`, `created_at`)
3. `office` (**`office_id`**, `office_code` [CK], `office_name`, `city`, `timezone`, `address`, `is_active`)
4. `floor` (**`floor_id`**, `office_id` [FK -> `office`], `floor_number`, `floor_name`, `total_area_sqft`) — CK: `(office_id, floor_number)`
5. `workspace_zone` (**`zone_id`**, `floor_id` [FK -> `floor`], `zone_code` [CK], `zone_name`, `zone_category`, `max_occupancy`)
6. `workspace_resource` (**`resource_id`**, `zone_id` [FK -> `workspace_zone`], `resource_code` [CK], `resource_name`, `resource_type`, `status`, `is_bookable`, `created_at`) — CK: `(resource_id, resource_type)` for subtype integrity
7. `desk` (**`resource_id`** [PK, FK], `resource_type` [FK -> `workspace_resource`, CHECK `='DESK'`], `desk_type`, `has_docking_station`, `is_near_window`)
8. `room` (**`resource_id`** [PK, FK], `resource_type` [FK -> `workspace_resource`, CHECK `='ROOM'`], `room_category`, `capacity`, `requires_approval`)
9. `amenity` (**`amenity_id`**, `amenity_code` [CK], `amenity_name`, `category`)
10. `resource_amenity` (**`resource_id, amenity_id`** [Composite PK, FKs], `quantity`, `notes`)
11. `booking` (**`booking_id`**, `booking_ref` [CK], `emp_id` [FK -> `employee`], `resource_id` [FK -> `workspace_resource`], `start_time`, `end_time`, `purpose`, `attendee_count`, `booking_status`, `created_at`, `updated_at`)
12. `cancellation` (**`cancellation_id`**, `booking_id` [CK, FK -> `booking`], `cancelled_by_emp_id` [FK -> `employee`], `reason`, `cancelled_at`)
13. `access_log` (**`access_id`**, `booking_id` [FK -> `booking`], `emp_id` [FK -> `employee`], `resource_id` [FK -> `workspace_resource`], `check_in_time`, `check_out_time`, `access_method`, `verified_by_emp_id` [FK -> `employee`])
14. `booking_audit_log` (**`audit_id`**, `booking_id` [FK -> `booking`], `action_type`, `old_status`, `new_status`, `changed_by`, `changed_at`, `details`)

### Star Schema Analytics Mart (3 Tables)
15. `dim_date` (**`date_key`**, `full_date` [CK], `day_of_week`, `is_weekend`, `week_of_year`, `month_num`, `year_num`)
16. `dim_resource` (**`resource_key`**, `resource_id` [CK], `resource_code`, `resource_type`, `office_code`, `office_name`, `floor_number`, `zone_code`, `zone_name`, `capacity`)
17. `fact_utilization` (**`fact_id`**, `date_key` [FK], `resource_key` [FK], `dept_id` [FK], `total_bookings`, `completed_bookings`, `no_show_bookings`, `cancelled_bookings`, `booked_minutes`, `actual_occupied_minutes`, `utilization_pct`) — CK: `(date_key, resource_key, dept_id)`

---

## 2. Functional Dependencies (FDs) & Candidate-Key Analysis

### Key Relation 1: `employee`
- Attributes: `{emp_id, emp_code, full_name, email, dept_id, manager_id, emp_role, badge_number, is_active, created_at}`
- Non-trivial FDs:
  - `emp_id -> emp_code, full_name, email, dept_id, manager_id, emp_role, badge_number, is_active, created_at`
  - `emp_code -> emp_id`
  - `email -> emp_id`
  - `badge_number -> emp_id`
- **Candidate Keys:** `{emp_id}`, `{emp_code}`, `{email}`, `{badge_number}`
- **Closure Check:** Each candidate key determines all 10 attributes; no proper subset of any candidate key is a key. All determinants are superkeys -> **BCNF**.

### Key Relation 2: `floor` & `workspace_zone` & `workspace_resource`
- In `floor`:
  - `floor_id -> office_id, floor_number, floor_name, total_area_sqft`
  - `(office_id, floor_number) -> floor_id, floor_name, total_area_sqft`
  - Candidate Keys: `{floor_id}`, `{office_id, floor_number}`. Every determinant is a superkey -> **BCNF**.
- Note why `office_name` / `city` are NOT in `floor` or `workspace_resource`: if `office_name` were in `floor`, we would have `office_id -> office_name` (partial/transitive dependency violating 2NF/3NF). Separating `office -> floor -> workspace_zone -> workspace_resource` achieves **BCNF**.

### Key Relation 3: `resource_amenity`
- Attributes: `{resource_id, amenity_id, quantity, notes}`
- FDs: `{resource_id, amenity_id} -> quantity, notes`
- Candidate Key: `{resource_id, amenity_id}`
- Note why `amenity_name` and `category` are NOT in `resource_amenity`: `{amenity_id} -> amenity_name, category` would be a partial dependency on `{resource_id, amenity_id}`, violating **2NF**. Moving them to `amenity` guarantees **BCNF**.

### Key Relation 4: `booking`
- Attributes: `{booking_id, booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status, created_at, updated_at}`
- FDs:
  - `booking_id -> booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status, created_at, updated_at`
  - `booking_ref -> booking_id`
- Candidate Keys: `{booking_id}`, `{booking_ref}`
- **3NF / BCNF Check:** Cancellation attributes (`cancelled_by_emp_id`, `reason`, `cancelled_at`) are NOT stored inside `booking` (which would cause `NULL`s for non-cancelled bookings and transitive/partial semantics on `booking_status = 'CANCELLED'`), and `room.capacity` is NOT stored inside `booking` (`resource_id -> capacity` would violate 3NF). Thus `booking` is in **BCNF**.

---

## 3. Step-by-Step Normalization Proof (1NF -> 2NF -> 3NF -> BCNF)

Consider a hypothetical unnormalized Universal Relation (`UNF`) for workspace allocation:
`RAW_ALLOCATION(booking_id, emp_id, emp_name, dept_id, dept_name, office_id, office_name, floor_no, zone_name, resource_id, resource_type, room_capacity, desk_docking, amenities_list, start_time, end_time, cancel_reason, access_logs_list)`

1. **1NF (Eliminate Repeating Groups & Multi-valued Attributes):**
   - `amenities_list` (e.g., `"Monitor, Webcam"`) and `access_logs_list` violate atomicity.
   - We decompose repeating amenities into `resource_amenity(resource_id, amenity_id, quantity)` and repeating badge scans into `access_log(access_id, booking_id, ...)`. Every attribute is now atomic -> **1NF**.
2. **2NF (Eliminate Partial Dependencies on Composite Keys):**
   - In `{resource_id, amenity_id, amenity_name, category, quantity}`, `amenity_id -> amenity_name, category` depends only on part of the composite PK.
   - Extracting `amenity(amenity_id, amenity_code, amenity_name, category)` leaves `resource_amenity` fully functionally dependent on `{resource_id, amenity_id}` -> **2NF**.
3. **3NF (Eliminate Transitive Dependencies):**
   - In `booking` / `employee` / `workspace`:
     - `emp_id -> dept_id -> dept_name, cost_center` -> extracted `department`.
     - `resource_id -> zone_id -> floor_id -> office_id -> office_name, city` -> decomposed into `office`, `floor`, `workspace_zone`, `workspace_resource`.
     - `booking_id -> resource_id -> capacity` -> separated into `room(resource_id, capacity, ...)`.
   - No non-prime attribute is transitively dependent on any candidate key -> **3NF**.
4. **BCNF (Every Determinant Must Be a Superkey):**
   - Check every relation's non-trivial FDs `X -> Y`:
     - In `department`, `employee`, `office`, `floor`, `workspace_zone`, `workspace_resource`, `desk`, `room`, `amenity`, `resource_amenity`, `booking`, `cancellation`, `access_log`, `booking_audit_log`, every left-hand side `X` is a candidate key (superkey).
   - **Why `dim_resource` (Star Schema) is intentionally denormalized:** In the OLAP analytics mart (`dim_resource`), `office_name`, `floor_number`, and `zone_name` are intentionally co-located in 2NF/3NF-denormalized form to eliminate 4-way star joins during high-volume BI dashboard slicing, while the OLTP system of record remains strictly **BCNF**.

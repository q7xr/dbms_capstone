# Smart Office Seat & Co-working Space Allocation System (DBMS Capstone Project 3)

A production-grade polyglot database system implementing **Project 3** from the DBMS Capstone Briefs (CO1–CO4) with **MySQL 8.0** as the transactional system of record + Star Schema analytics mart, **MongoDB** as the CO4 flexible workspace/telemetry store, and an **Express + Web UI** application layer.

## Architecture Overview
- **MySQL (`smart_workspace_db`)**: 14 BCNF OLTP tables (with `WORKSPACE_RESOURCE -> DESK / ROOM` EER specialization), 3 CO4 Star Schema tables (`dim_date`, `dim_resource`, `fact_utilization`), 3 views, 2 functions, 6 triggers, 4 stored procedures (including cursor sweep & ETL), pessimistic `FOR UPDATE` concurrency control, and 4-role RBAC.
- **MongoDB (`smart_workspace_nosql`)**: 3 collections (`workspace_profiles`, `amenity_catalog`, `sensor_telemetry`) with JSON schema validation, compound/array indexes, CRUD, and 4 aggregation pipelines reconciled against MySQL bookings.
- **Application Layer (`src/` & `public/`)**: Parameterized `mysql2` + `mongodb` REST API and interactive multi-tab management console.

## Quick Start (Deployment-Safe)

1. **Configure Environment:**
   ```powershell
   Copy-Item .env.example .env
   ```
   Update `MYSQL_ADMIN_PASSWORD` (and any custom ports/hosts/passwords) in `.env`.

2. **Install Dependencies:**
   ```powershell
   npm install
   ```

3. **Initialize Databases (Idempotent):**
   ```powershell
   npm run setup
   ```
   This executes `sql/01_schema_ddl.sql`, `sql/02_programmability.sql`, `sql/03_seed_data.sql`, `sql/07_rbac_security.sql`, provisions the least-privilege service & role users, runs the Star Schema ETL, and initializes/seeds MongoDB.

4. **Run Verification & Integration Tests:**
   ```powershell
   npm run verify:all
   npm run verify:concurrency
   npm run verify:security
   npm test
   ```

5. **Start the Web Application:**
   ```powershell
   npm start
   ```
   Open `http://localhost:3000`.

## Project Documentation
- [Phase 1 — Requirement Analysis & Business Rules](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/docs/PHASE_1_REQUIREMENTS_AND_BUSINESS_RULES.md)
- [Phase 2 — Conceptual Design (ER / EER)](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/docs/PHASE_2_CONCEPTUAL_ER_EER.md)
- [Phase 3 — Relational Schema, FDs & Normalization](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/docs/PHASE_3_RELATIONAL_SCHEMA_AND_NORMALIZATION.md)
- [Phases 4–7 — Execution, Concurrency, Security & Verification](file:///c:/Users/justs/OneDrive/Desktop/Dbms_Project_3/docs/PHASE_4_TO_7_EXECUTION_AND_REPORT.md)

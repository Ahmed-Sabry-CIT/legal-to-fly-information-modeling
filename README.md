Legal to Fly: Airline Crew Rostering
An Information Modeling and Relational Database Design project modeling an operational Airline Crew Rostering & Regulatory Compliance System. The database ensures every flight leg is staffed by qualified crew members while enforcing aviation duty-time, rest-period, and home-base regulations during dynamic operational disruptions (swaps, sick leaves, and reassignments).
📋 Problem Overview
Airline operations require assigning pilots and cabin crew to multi-leg flights while strictly adhering to aviation safety regulations and operational constraints:
 * Qualification Verification: Crew members must hold active, non-expired qualifications matching the assigned aircraft type, required languages, and medical clearance standards.
 * Duty & Rest Compliance: Assignments must respect maximum flight/duty hour limits, minimum mandatory rest windows between duty periods, and home-base constraints.
 * Dynamic Roster Disruptions: Crew members frequently swap flights, call in sick, or receive mid-month reassignments. Operations management requires immediate visibility into rule violations and eligible replacement candidates.
🏗️ Core Domain Entities & Scope
The conceptual E-R and 3NF relational schema models the following core domains:
| Domain Area | Entities & Concepts Modeled |
|---|---|
| Personnel & Credentials | Crew members, operational ranks (e.g., Captain, First Officer, Purser, Flight Attendant), home bases, and qualifications (aircraft type ratings, language proficiencies, medical clearances) tracked with issue and expiry dates. |
| Flight Operations | Flights, individual flight legs (origin, destination, scheduled/actual departure & arrival), aircraft types, and required crew positions per leg. |
| Rostering & Compliance | Duty periods, crew-to-leg assignments, flight swaps, crew absences (sick leave, training, vacation), and business rules governing duty limits and rest intervals (documenting database-level vs. application-level enforcement). |
🔍 Key Validation Queries
The relational implementation and test dataset are designed to answer core operational and compliance queries (alongside extended analytical queries):
 * Qualified & Rested Replacement Candidates: Identify crew members qualified for a given aircraft type A who have at least 12 hours of rest prior to flight leg L.
 * Understaffed Flight Legs: Detect scheduled flight legs with missing or unfilled required crew positions.
 * Expiring Qualifications Alert: Flag crew members whose required qualifications expire within 30 days and who hold active roster assignments beyond that expiry date.
 * Extended Operational Queries (8+ Total): Monthly cumulative duty-hour violations, sick-call replacement candidates, chained swap audit history, home-base departure/return compliance, crew utilization by rank, and the flagged-assignment exception queue (`EQ4`–`EQ9`).
📦 Project Deliverables & Repository Structure
This repository organizes all four required core deliverables plus the optional Bonus Deliverable 5 (System Design Document):
legal-to-fly-information-modeling/
├── README.md
├── LICENSE
└── airline-roster-db/
    ├── docs/
    │   ├── solution_document.pdf            # Integrated final Solution Document (compiled 19 Dec)
    │   ├── solution_document.md             # Markdown source of the Solution Document
    │   ├── system_design_document.pdf       # Bonus Deliverable 5: System Design Document (8 pages, +5 marks)
    │   ├── system_design_document.md        # Markdown source of the Bonus System Design Document
    │   ├── problems_faced_log.md            # Problems Faced Log P1–P7
    │   ├── defense_readiness.md             # Surprise change matrix + dry-run oral Q&A (all 6 members)
    │   ├── requirements_analysis.md          # Business problem, 10+ client interview questions, assumptions, rules
    │   ├── conceptual_er_model.md            # Conceptual entities, keys, cardinalities, rule mapping
    │   ├── normalization.md                  # UNF → 1NF → 2NF → 3NF proofs on two raw operational forms
    │   ├── logical_relational_schema.md      # Relational notation, data dictionary, FK matrix
    │   ├── physical_ddl_and_defense_guide.md # Enforcement architecture, index alignment, CR-1–CR-5 playbooks
    │   ├── sql_queries_and_validation.md     # Query catalogue, relational algebra, results, validation evidence
    │   └── diagrams/                         # SVG/PNG diagrams + Mermaid sources in diagrams/src/
    ├── sql/
    │   ├── 01_schema.sql                     # 3NF DDL: 17 tables, constraints, GiST exclusion, triggers
    │   ├── 02_seed_data.sql                  # Seed data with engineered edge and violation cases
    │   └── 03_queries.sql                    # 3 mandatory + 6 extended compliance queries (9 total)
    ├── outputs/
    │   ├── query_results.txt                 # Logged execution results of all 9 queries
    │   └── e2e_reproduction_log.txt          # End-to-end build & verification log (19 Dec 2026, ALL CHECKS PASSED)
    └── tests/
        ├── run_full_pipeline.sh              # One-command pipeline: schema → seed → queries → both test suites
        ├── ddl_verification_tests.sql        # Rolled-back DDL/trigger verification suite (T01–T24)
        └── edge_case_tests.sql               # Boundary + negative tests on the 17-table schema (rolled back)

📋 Requirements Analysis & Business Rules (Kickoff — Youssef Mohamed Ahmed Mahmoud, ID 931230373)
 * Requirements Specification: `airline-roster-db/docs/requirements_analysis.md` — Plain-language problem formulation, 12 client interview questions (`Q1`–`Q12`), modeling assumptions, 16 entity definitions, 20 formal two-sentence relationship rules, business rule enforcement matrix (`R01`–`R10`), and rejected design alternatives.
 * Diagrams (SVG in `docs/diagrams/`): `use_case_diagram.svg`, `rule_enforcement_matrix.svg`, `cardinality_sentence_map.svg`.

🧩 Conceptual Model & Normalization (Gate 1 — Saeed Nadeem Saeed Shaarawy, ID 931230139)
 * Conceptual E-R model: `airline-roster-db/docs/conceptual_er_model.md` — 16 conceptual entities (17 physical 3NF tables after resolving M:N `ranks` ↔ `crew_positions`), keys, cardinalities, weak and associative entities, rule mapping.
 * Normalization proof: `airline-roster-db/docs/normalization.md` — UNF to 3NF on the Monthly Crew Roster Sheet and the Flight Leg Qualification Matrix.
 * Diagrams (SVG + Mermaid source in `docs/diagrams/src/`): `er_conceptual.svg`, `normalization_transformation.svg`, `weak_entity_resolution.svg`.

🗄️ Logical Schema & Physical DDL (Gate 2 — Shehab Hossam El-Din Helmy Mohamed)
 * Logical Relational Schema Specification: `airline-roster-db/docs/logical_relational_schema.md` — Formal relational notation, data dictionary, and 21-FK referential integrity matrix across 17 strict-3NF tables (including composite-PK `rank_position_eligibilities`).
 * Runnable PostgreSQL 15+ DDL Script: `airline-roster-db/sql/01_schema.sql` — Idempotent cascading teardown, 17 tables, 21 FKs (16 `RESTRICT`, 5 `CASCADE`), 15 natural `UNIQUE` constraints, 41 `CHECK` constraints, 1 GiST `EXCLUDE` for non-overlapping duties (`R02`), 8 PL/pgSQL triggers (4 `BEFORE` guard + 4 `AFTER` auto-flagging covering `R05`/`R06`/`R08`/`R09`/`R10`), 2 transactional validation functions, and 19 explicit B-tree indexes (2 partial unique + 17 performance; 20 non-PK/UK indexes including GiST).
 * Automated DDL Verification Suite: `airline-roster-db/tests/ddl_verification_tests.sql` — Seed-safe rolled-back PostgreSQL test suite (T01–T24) verifying CHECK constraints, GiST overlap blocking, all 8 triggers, both validation functions, chained swaps, and `RESTRICT`/`CASCADE` FK actions.
 * Physical Architecture & Surprise Change Defense Guide: `airline-roster-db/docs/physical_ddl_and_defense_guide.md` — 4-layer enforcement architecture, index alignment, 5 surprise change request DDL playbooks (`CR-1`–`CR-5`), and engineering problems log handoff.
 * Diagrams (SVG + Mermaid source in `airline-roster-db/docs/diagrams/src/`): `relational_schema.svg`, `constraint_trigger_architecture.svg`, `schema_change_impact_map.svg`.

🔎 SQL Queries & Compliance Validation (Gate 3 — Youssef Eid Helal)
 * Query Suite: `airline-roster-db/sql/03_queries.sql` — 3 mandatory compliance queries (`MQ1` qualified & rested candidates for aircraft A before leg L, `MQ2` understaffed legs, `MQ3` 30-day qualification expiry alerts with assignments past expiry) plus 6 extended analytical queries (`EQ4` monthly duty-hour violations, `EQ5` sick-call replacement candidates, `EQ6` chained swap audit history, `EQ7` home-base compliance, `EQ8` crew utilization by rank, `EQ9` flagged assignment exception queue).
 * Logged Results: `airline-roster-db/outputs/query_results.txt` — full formatted execution output of all 9 queries on PostgreSQL 17.7 against the 17-table schema and seed dataset (anchor `as_of_date = 2026-12-12`).
 * Query & Validation Guide: `airline-roster-db/docs/sql_queries_and_validation.md` — query catalogue, relational algebra, per-query result interpretation, validation evidence, and defense assumptions.
 * Seed Data Alignment: `airline-roster-db/sql/02_seed_data.sql` reconciled to the 17-table Gate 2 schema (idempotent, preserves all engineered edge cases: <12h rest, 30-day expiry, unfilled positions, chained swaps, sick-call auto-flag, home-base mismatches, monthly hour violations).
 * Diagrams (SVG + Mermaid source in `docs/diagrams/src/`): `query_join_relational_algebra_flow.svg`, `roster_change_rule_validation_sequence.svg`, `rest_window_expiry_interval_logic.svg`.

🧪 Test Data Curation & Edge-Case Diagrams (Gate 3 — Ahmed Sabry Hamza Heikal, ID 931230030)
 * `airline-roster-db/docs/diagrams/Test Data Dependency & Insertion Order DAG.png` (+ Mermaid source `docs/diagrams/src/test_data_dependency_dag.mmd`) — FK-safe 5-tier insertion order across all 17 tables with verified seed row counts.
 * `airline-roster-db/docs/diagrams/temporal_timeline_overlap_test_cases.svg` (+ Mermaid source in `docs/diagrams/src/`) — rest-gap boundary cases (≥ 12h pass / < 12h fail), half-open interval overlap tests, and 30-day qualification expiry windows.
 * `airline-roster-db/docs/diagrams/Roster Swap & Absence State Lifecycle Diagram (UML State Machine).png` (+ Mermaid source `docs/diagrams/src/roster_swap_absence_lifecycle.mmd`) — UML 2.5 swap, assignment, and absence state lifecycles aligned to the 17-table schema.

📚 Documentation Integration, Problems Log & Defense Readiness (Day 17 — Mostafa Makkawy Mohamed, ID 931250616)
 * Solution Document (final assembly): `airline-roster-db/docs/solution_document.pdf` (+ source `solution_document.md`) — integrates all four deliverables, attribution table, verification evidence, surprise change matrix and defense walkthrough (16 pages).
 * Problems Faced Log: `airline-roster-db/docs/problems_faced_log.md` — 7 genuine engineering entries (`P1`–`P7`) with what went wrong, root cause, fix and lesson learned.
 * Defense Readiness Pack: `airline-roster-db/docs/defense_readiness.md` — Surprise Change Request impact matrix (`CR-1`–`CR-5`) and dry-run oral Q&A for all 6 members.
 * End-to-End Reproduction: `airline-roster-db/outputs/e2e_reproduction_log.txt` — full build from an empty database on 19 Dec 2026: 17 tables, 8 triggers, 10 functions, 21 FKs; seed idempotent; 9/9 queries with row counts `3, 15, 3, 2, 2, 6, 63, 9, 1`; DDL suite `T01`–`T24` passed; edge-case suite passed; **ALL CHECKS PASSED**. Reproduce with `bash airline-roster-db/tests/run_full_pipeline.sh` (or run each SQL file listed below).
 * Verification fixes from the 19 Dec run: `tests/edge_case_tests.sql` rewritten for the 17-table schema (it still used the old 13-table `crew_rostering` names); `tests/ddl_verification_tests.sql` T24a now catches `restrict_violation` (`23001`) for `ON DELETE RESTRICT`.
 * Diagrams (SVG + Mermaid source in `docs/diagrams/src/`): `build_verification_pipeline.svg` (UML Activity: end-to-end build & verification pipeline), `surprise_business_rule_impact_matrix.svg`, `defense_walkthrough_map.svg`.

🏛️ Bonus Deliverable 5 — Production System Design & Service Architecture (+5 Marks)
 * System Design Document (8 pages, within the 8-page limit including diagrams): `airline-roster-db/docs/system_design_document.pdf` (+ Markdown source `airline-roster-db/docs/system_design_document.md`) — decomposes Legal to Fly into 5 business-area microservices (`Crew Directory & Eligibility`, `Qualification & Licensing`, `Flight Schedule & Staffing`, `Duty & Roster Execution`, `Disruption & Roster Swap`) with a 17/17 single-owner Table Ownership Matrix, hybrid sync/async cross-service `MQ1` query resolution, 5 domain-anchored design patterns (2 architectural + 3 OO: Database per Service + Outbox Pub/Sub, API Gateway + Repository, Strategy, State, Observer), the Idea #3 Critical Flow (*"Swap two crew members on a flight and check the rest and qualification rules"*) with fail-closed & Saga failure handling, 5-role security/RBAC design, and oral defense Q&A.
 * Bonus Architecture, Pattern & Sequence Diagrams (vector SVG in `docs/diagrams/`): `bonus_system_architecture.svg`, `bonus_patterns_arch_classes.svg`, `bonus_patterns_oo_classes.svg`, `bonus_swap_critical_flow_sequence.svg`.

> Diagram format note: all diagrams are delivered as vector SVG (or high-resolution PNG) with Mermaid sources kept in `docs/diagrams/src/`. Labels and row counts inside the diagrams are kept consistent with `sql/03_queries.sql` and `outputs/query_results.txt`.

🚀 Quick Start
 * Create the Schema: Execute `airline-roster-db/sql/01_schema.sql` in PostgreSQL 15+ to initialize all 17 3NF tables, keys, triggers, and integrity constraints (and optionally verify with `airline-roster-db/tests/ddl_verification_tests.sql`).
 * Load Sample Data: Run `airline-roster-db/sql/02_seed_data.sql` to populate realistic crew rosters, qualifications, legs, swaps, absences, and boundary test cases.
 * Run Verification Queries: Execute `airline-roster-db/sql/03_queries.sql` and compare outputs against `airline-roster-db/outputs/query_results.txt`.
 * Run Both Test Suites (rolled back): Execute `airline-roster-db/tests/ddl_verification_tests.sql` and `airline-roster-db/tests/edge_case_tests.sql`. Or run everything in one command: `bash airline-roster-db/tests/run_full_pipeline.sh`.
📌 Project Guidelines & Verification Checklist
 * [x] Client Interview & Assumptions: At least 10 clarifying client questions documented alongside explicit modeling assumptions.
 * [x] 3NF Normalization: Two raw operational forms normalized step-by-step to Third Normal Form (3NF).
 * [x] Business Rule Enforcement Matrix: Explicit documentation of where each rest, duty-hour, and qualification rule is enforced (DDL constraints, triggers, or query/application layer).
 * [x] End-to-End Reproducibility: Schema, seed, 9 queries, DDL suite (T01–T24) and edge-case suite ran cleanly from an empty database on 19 Dec 2026 (`outputs/e2e_reproduction_log.txt`).
 * [x] Edge-Case Test Coverage: Minimum 15 records in primary tables covering expired medicals/ratings, insufficient rest windows, overlapping swaps, and missing leg positions.
 * [x] Bonus Deliverable 5 (System Design Document ≤ 8 Pages): 5 microservices owning all 17 core tables, full architecture diagram (sync vs. async), cross-service `MQ1` resolution, 5 design patterns with UML class diagrams, Idea #3 crew-swap critical flow sequence diagram with failure handling, and 5-role security matrix.



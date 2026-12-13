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
 * Extended Operational Queries (8+ Total): Additional queries covering duty-hour accumulation per duty period, swap audit trails, absence impact analysis, and home-base turnaround compliance.
📦 Project Deliverables & Repository Structure
This repository organizes all four required project deliverables:
legal-to-fly-rostering/
├── docs/
│   ├── solution_document.md      # Problem analysis, 10+ client interview Q&As, assumptions, entity/relationship definitions, design trade-offs
│   ├── er_diagram.png            # Conceptual E-R diagram & 3NF relational schema notation
│   ├── normalization.md          # Step-by-step normalization (UNF → 1NF → 2NF → 3NF) from raw operational forms
│   └── problems_faced.md         # Log of 5+ modeling/implementation problems, root causes, fixes, and lessons learned
├── sql/
│   ├── 01_schema_ddl.sql         # Clean 3NF DDL script with primary keys, foreign keys, CHECK constraints, and triggers
│   ├── 02_seed_data.sql          # Sample test data (15+ rows per main table, including edge & violation cases)
│   └── 03_queries.sql            # 8+ verification and compliance queries
├── outputs/
│   └── query_results.txt         # Logged execution results proving query correctness on test data
└── README.md

🧩 Conceptual Model & Normalization
 * Conceptual E-R model: `airline-roster-db/docs/conceptual_er_model.md` — 16 entities, keys, cardinalities, weak and associative entities, rule mapping.
 * Normalization proof: `airline-roster-db/docs/normalization.md` — UNF to 3NF on the Monthly Crew Roster Sheet and the Flight Leg Qualification Matrix.
 * Diagrams (SVG + Mermaid source in `docs/diagrams/src/`): `er_conceptual.svg`, `normalization_transformation.svg`, `weak_entity_resolution.svg`.

🗄️ Logical Schema & Physical DDL (Gate 2 — Shehab Hossam El-Din Helmy Mohamed)
 * Logical Relational Schema Specification: `airline-roster-db/docs/logical_relational_schema.md` — Formal relational notation, data dictionary, and 21-FK referential integrity matrix across 17 strict-3NF tables (including composite-PK `rank_position_eligibilities`).
 * Runnable PostgreSQL 15+ DDL Script: `airline-roster-db/sql/01_schema.sql` — Idempotent cascading teardown, 17 tables, 21 FKs (16 `RESTRICT`, 5 `CASCADE`), 15 natural `UNIQUE` constraints, 41 `CHECK` constraints, 1 GiST `EXCLUDE` for non-overlapping duties (`R02`), 8 PL/pgSQL triggers (4 `BEFORE` guard + 4 `AFTER` auto-flagging covering `R05`/`R06`/`R08`/`R09`/`R10`), 2 transactional validation functions, and 19 explicit B-tree indexes (2 partial unique + 17 performance; 20 non-PK/UK indexes including GiST).
 * Automated DDL Verification Suite: `airline-roster-db/tests/ddl_verification_tests.sql` — Seed-safe rolled-back PostgreSQL test suite (T01–T24) verifying CHECK constraints, GiST overlap blocking, all 8 triggers, both validation functions, chained swaps, and `RESTRICT`/`CASCADE` FK actions.
 * Physical Architecture & Surprise Change Defense Guide: `airline-roster-db/docs/physical_ddl_and_defense_guide.md` — 4-layer enforcement architecture, index alignment, 5 surprise change request DDL playbooks (`CR-1`–`CR-5`), and engineering problems log handoff.
 * Diagrams (SVG + Mermaid source in `airline-roster-db/docs/diagrams/src/`): `relational_schema.svg`, `constraint_trigger_architecture.svg`, `schema_change_impact_map.svg`.

🚀 Quick Start
 * Create the Schema: Execute `airline-roster-db/sql/01_schema.sql` in PostgreSQL 15+ to initialize all 17 3NF tables, keys, triggers, and integrity constraints (and optionally verify with `airline-roster-db/tests/ddl_verification_tests.sql`).
 * Load Sample Data: Run sql/02_seed_data.sql to populate realistic crew rosters, qualifications, legs, swaps, absences, and boundary test cases.
 * Run Verification Queries: Execute sql/03_queries.sql and compare outputs against outputs/query_results.txt.
📌 Project Guidelines & Verification Checklist
 * [x] Client Interview & Assumptions: At least 10 clarifying client questions documented alongside explicit modeling assumptions.
 * [x] 3NF Normalization: Two raw operational forms normalized step-by-step to Third Normal Form (3NF).
 * [x] Business Rule Enforcement Matrix: Explicit documentation of where each rest, duty-hour, and qualification rule is enforced (DDL constraints, triggers, or query/application layer).
 * [x] Edge-Case Test Coverage: Minimum 15 records in primary tables covering expired medicals/ratings, insufficient rest windows, overlapping swaps, and missing leg positions.



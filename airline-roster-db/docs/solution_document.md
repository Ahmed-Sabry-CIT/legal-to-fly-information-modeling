# Legal to Fly — Airline Crew Rostering

## Solution Document

**Idea #3 — Legal to Fly: Airline Crew Rostering**  
**Information Modeling Project — Final Delivery, 19 December 2026**

| Item | Detail |
| --- | --- |
| Deliverable | 1 of 4 — Solution Document (integrated final assembly) |
| Compiled by | Mostafa Makkawy Mohamed (ID: 931250616) — Problems Log, Documentation Integration & Defense Readiness Lead |
| Date | 19 December 2026 |
| Database target | PostgreSQL 15+ (17-table 3NF schema, `airline_roster_db`) |
| Repository | `legal-to-fly-information-modeling/airline-roster-db/` |

---

## Table of Contents

1. Executive Summary
2. Team, Roles and Attribution
3. Business Problem, Scope and Requirements
4. Conceptual E-R Model and Normalization (UNF → 3NF)
5. Logical Relational Schema
6. Physical DDL and Enforcement Architecture
7. Sample Data and Boundary Cases
8. SQL Queries and Compliance Results
9. Problems Faced Log (Summary)
10. End-to-End Database Reproduction Evidence
11. Surprise Change Request Readiness
12. Defense Walkthrough
13. Repository Structure and Reproduction Commands

---

## 1. Executive Summary

An airline must staff every flight leg with crew who are legally eligible, current on their credentials and rested. The Legal to Fly database models this problem for one airline in one operating month (December 2026). It tracks pilots and cabin crew, ranks, home bases, time-bound qualifications (aircraft type ratings, medical certificates, language and safety certificates), flights and flight legs, minimum staffing per leg position, duty periods, versioned leg assignments, absences and roster swaps.

The solution delivers four connected components:

| # | Deliverable | Files | Owner |
| --- | --- | --- | --- |
| 1 | Solution Document | `docs/solution_document.pdf` (this document) and module docs | Mostafa (assembly), all modules |
| 2 | Database Design and Runnable DDL | `sql/01_schema.sql`, `tests/ddl_verification_tests.sql` | Shehab |
| 3 | Problems Faced Log | `docs/problems_faced_log.md` (7 entries, P1–P7) | Mostafa |
| 4 | Sample Data and SQL Queries | `sql/02_seed_data.sql`, `sql/03_queries.sql`, `outputs/query_results.txt` | Ahmed, Youssef Eid |

Key facts verified on 19 December 2026 from an empty database (`outputs/e2e_reproduction_log.txt`):

- **17 tables in strict 3NF**, 21 foreign keys (16 `RESTRICT`, 5 `CASCADE`), 15 natural `UNIQUE` constraints, 41 `CHECK` constraints, 1 GiST `EXCLUDE` constraint, 8 PL/pgSQL triggers, 2 validation functions, 19 explicit B-tree indexes (20 non-PK/UK indexes including GiST).
- **Seed data**: 17 tables populated, 15+ rows per core table, exact re-run idempotency, zero broken foreign keys, zero unintended rest violations. Trigger side effects: 75 `ACTIVE`, 1 `FLAGGED` (assignment 27 from sick call ABS-2026-001), 2 `SUPERSEDED` (chain v1 → v2 → v3).
- **Queries**: 9 of 9 executed without error (3 mandatory + 6 extended), deterministic output, row counts identical to the logged results: MQ1 = 3, MQ2 = 15 (17 open slots), MQ3 = 3, EQ4 = 2, EQ5 = 2, EQ6 = 6, EQ7 = 63, EQ8 = 9, EQ9 = 1.
- **Test suites**: DDL verification T01–T24 passed; rewritten edge-case suite passed; both run in rolled-back transactions and leave the seed row counts unchanged.

---

## 2. Team, Roles and Attribution

| Member | Student ID | Role | Primary deliverables | Deadline |
| --- | --- | --- | --- | --- |
| Youssef Mohamed Ahmed Mahmoud | 931230373 | Requirements Analysis, Client Interview & Business Rules Lead | `requirements_analysis.md`, `use_case_diagram.svg`, `rule_enforcement_matrix.svg`, `cardinality_sentence_map.svg` | Dec 8 |
| Saeed Nadeem Saeed Shaarawy | 931230139 | Conceptual E-R Modeling & Normalization Lead | `conceptual_er_model.md`, `normalization.md`, `er_conceptual.svg`, `normalization_transformation.svg`, `weak_entity_resolution.svg` | Dec 11 |
| Shehab Hossam El-Din Helmy Mohamed | 931230153 | Logical Schema & Physical DDL Engineering Lead | `logical_relational_schema.md`, `physical_ddl_and_defense_guide.md`, `sql/01_schema.sql`, `tests/ddl_verification_tests.sql`, `relational_schema.svg`, `constraint_trigger_architecture.svg`, `schema_change_impact_map.svg` | Dec 13 |
| Ahmed Sabry Hamza Heikal | 931230030 | Test Data Curation & Edge-Case Seeding Lead | `sql/02_seed_data.sql`, `docs/diagrams/Test Data Dependency & Insertion Order DAG.png`, `temporal_timeline_overlap_test_cases.svg`, `Roster Swap & Absence State Lifecycle Diagram (UML State Machine).png` | Dec 15 |
| Youssef Eid Helal | 931250648 | SQL Query Engineering & Compliance Validation Lead | `sql/03_queries.sql`, `outputs/query_results.txt`, `sql_queries_and_validation.md`, `query_join_relational_algebra_flow.svg`, `roster_change_rule_validation_sequence.svg`, `rest_window_expiry_interval_logic.svg` | Dec 17 |
| Mostafa Makkawy Mohamed | 931250616 | Problems Log, Documentation Integration & Defense Readiness Lead | `problems_faced_log.md`, `solution_document.pdf` (this document), `defense_readiness.md`, `build_verification_pipeline.svg`, `surprise_business_rule_impact_matrix.svg`, `defense_walkthrough_map.svg`, `outputs/e2e_reproduction_log.txt`, `tests/run_full_pipeline.sh`, rewritten `tests/edge_case_tests.sql`, T24a fix in `tests/ddl_verification_tests.sql` | Dec 19 |

All documents keep their original author headers. This solution document only integrates and cross-references them; it does not replace module ownership.

---

## 3. Business Problem, Scope and Requirements

### 3.1 Problem

Airline operations must assign enough pilots and cabin crew to each flight leg while each assigned crew member is eligible for the position, holds valid credentials and has sufficient rest. A roster may look complete while a rating has expired, a duty overlaps, or a crew member has called in sick. Delays, aircraft substitutions and swaps can break compliance after the roster is published. The system records the operational facts and supports rule checks before confirmation and compliance reporting after changes.

### 3.2 Scope

In scope: crew members, ranks, bases, airports, qualifications with issue and expiry dates, aircraft types, flights, flight legs, required positions, duty periods, leg assignments, absences and roster swaps, plus the ten business rules R01–R10. Out of scope: payroll, training records, aircraft maintenance by tail number, fatigue scoring models, roster publication to crew devices and union seniority bidding.

### 3.3 Client questions and assumptions

Twelve client interview questions (Q1–Q12) cover duty boundaries, rest measurement, cumulative duty caps, standby and travel credit, home-base scope, swaps, sick calls, credential cutoffs and time zones, overlapping renewals, staffing and rank rules, language coverage and change review. Open assumptions are isolated in the design: the 100h monthly cap (EQ4), per-duty home-base scope (EQ7), the 12h rest baseline (MQ1, EQ5) and the full-leg credential cutoff (`issue_date <= dep_date_utc` and `expiry_date >= arr_date_utc`). Each open assumption has a prepared surprise change playbook (Section 11).

### 3.4 Business rules and enforcement summary

| Rule | Meaning | Main enforcement |
| --- | --- | --- |
| R01 | Valid records and date order | DDL `CHECK`, `UNIQUE`, `NOT NULL`, FKs |
| R02 | 12h rest between duties; no overlapping active duties | GiST `EXCLUDE` (overlap), `fn_check_duty_rest_gap()` (rest), MQ1 / EQ5 |
| R03 | Cumulative duty-hour limits | Transactional check and EQ4 / EQ8 reporting |
| R04 | Valid type rating, medical and required credentials cover the leg | `fn_check_assignment_eligibility()`, MQ1 / MQ3, R10 auto-flag trigger |
| R05 | Staffing, rank eligibility and one active placement per crew per leg | `rank_position_eligibilities`, `trg_leg_assignments_unique_active_crew_leg`, MQ2 |
| R06 | Leg must fit inside its duty period | `trg_leg_assignments_duty_window` |
| R07 | Home-base departure and return | EQ7 (scope pending Q5 / CR-5) |
| R08 | Sick call saves absence, preserves completed work, flags future active assignments | `trg_absences_flag_future_assignments`, EQ5 / EQ9 |
| R09 | Swaps keep full version history; approved swaps are immutable | `trg_swap_items_integrity`, `trg_roster_swaps_approval_check`, EQ6 |
| R10 | Schedule, duty and credential changes flag affected active assignments | 3 `AFTER UPDATE` triggers, EQ9 |

Rejected alternatives: fixed position columns on legs, one duty per leg, single expiry per crew member, overwriting assignments on swap, forcing all checks into row constraints, rejecting sick reports. Details are in `requirements_analysis.md`.

---

## 4. Conceptual E-R Model and Normalization (UNF → 3NF)

### 4.1 Conceptual model

The conceptual model has 16 entities: `ranks`, `airports`, `bases`, `crew_members`, `aircraft_types`, `qualification_types`, `crew_qualifications`, `crew_positions`, `flights`, `flight_legs`, `required_positions`, `duty_periods` (weak, owner `crew_members`), `leg_assignments` (associative), `absences`, `roster_swaps` and `swap_items` (weak, owner `roster_swaps`). Each entity has a surrogate key plus a natural business key. Each relationship is written as two sentences (one per direction) in `requirements_analysis.md` and mapped in `er_conceptual.svg`.

![Conceptual E-R diagram](diagrams/er_conceptual.svg)

Weak entities: `duty_periods` uses partial key `report_ts` with natural key (`crew_member_id`, `report_ts`); `swap_items` uses (`roster_swap_id`, `outgoing_assignment_id`). The ternary relationship ASSIGNS (crew member × leg position × duty period) resolves into the associative entity `leg_assignments`, which carries `assignment_version` so swap history is preserved.

### 4.2 Normalization proofs

`normalization.md` normalizes two raw operational forms step by step:

**Form A — Monthly Crew Roster Sheet.** UNF has repeating leg columns (`leg_1..leg_3`) and a multi-valued qualification cell. 1NF splits into `ROSTER_1NF` and `CREW_QUAL_1NF` with atomic cells. 2NF removes partial dependencies into `CREW`, `FLIGHT_LEG`, `DUTY`, `ASSIGNMENT`, `QUAL_TYPE` and `CREW_QUAL`. 3NF removes transitive dependencies: `rank_code → rank_name`, `home_base → base_airport`, `aircraft_type → family`, `dep_airport / arr_airport → airport_name`, `position_code → position_name`, producing the normalized operational tables alongside the disruption entities (`absences`, `roster_swaps`, `swap_items`) and the M:N resolution `rank_position_eligibilities` (17 tables in strict 3NF).

**Form B — Flight Leg Qualification Matrix.** Position requirement columns (`capt_req`, `fo_req`, ...) and language columns (`arabic_needed`, `french_needed`, ...) are repeating groups; `assigned_crew` and `qualified_crew` hold multi-valued text. 1NF creates `LEG_REQ_1NF`, `LEG_ASSIGN_1NF`, `LEG_LANG_1NF` and `CREW_QUAL_1NF`; 2NF removes partial dependencies; 3NF produces `required_positions`, `crew_positions`, `leg_assignments` and the credential tables. Language route minimums remain a client decision (Q11) with a prepared extension table (CR-4).

**Lossless check:** every dependency `X → A` creates a relation where `X` is a candidate key. Joining back on these keys reproduces `ROSTER_1NF` without spurious tuples (Section A.5).

![Normalization transformation](diagrams/normalization_transformation.svg)

---

## 5. Logical Relational Schema

The logical schema has **17 tables in strict 3NF**: the 16 conceptual entities plus one associative table, `rank_position_eligibilities(rank_id, crew_position_id)`, introduced to resolve the M:N relationship between ranks and crew positions (see Problems Log P1).

### 5.1 Formal relational notation

| Table | Key columns | Notes |
| --- | --- | --- |
| `ranks` | `rank_id` PK; `rank_code` UK | 9 rank codes (`CPT`, `SFO`, `FO`, `SO`, `PUR`, `SCC`, `SFA`, `FAS`, `FA`) |
| `airports` | `airport_id` PK; `airport_code` UK | IATA/ICAO code, `timezone_name` |
| `bases` | `base_id` PK; `base_code` UK; `airport_id` FK → `airports` | one airport per base |
| `crew_members` | `crew_member_id` PK; `employee_no` UK; `rank_id` FK; `home_base_id` FK | `is_active` supports soft retirement |
| `crew_positions` | `crew_position_id` PK; `position_code` UK | `requires_type_rating` distinguishes pilot and cabin seats |
| `rank_position_eligibilities` | PK (`rank_id`, `crew_position_id`) | associative table resolving M:N; no non-key attributes |
| `aircraft_types` | `aircraft_type_id` PK; `type_code` UK | `family` |
| `qualification_types` | `qualification_type_id` PK; `qual_code` UK; `aircraft_type_id` FK NULL | `qual_category`: TYPE_RATING requires aircraft type; MEDICAL/LANGUAGE forbid it |
| `crew_qualifications` | `crew_qualification_id` PK; UK (`crew_member_id`, `qualification_type_id`, `issuer`, `issuance_ref`) | issue/expiry dates, `proficiency_level`, `status`, `revoked_ts`; renewals kept as separate rows |
| `flights` | `flight_id` PK; UK (`carrier_code`, `flight_no`, `operating_date`, `occurrence_no`) | |
| `flight_legs` | `flight_leg_id` PK; UK (`flight_id`, `leg_seq`); FKs to flight, dep/arr airport, aircraft type | `leg_status`: DRAFT, PUBLISHED, DEPARTED, COMPLETED, DELAYED, CANCELLED |
| `required_positions` | `required_position_id` PK; UK (`flight_leg_id`, `crew_position_id`) | `min_count > 0` — the headcount requirement |
| `duty_periods` | `duty_period_id` PK; partial UK (`crew_member_id`, `report_ts`) WHERE `status = 'ACTIVE'` | `release_ts > report_ts`; GiST exclusion on `[report_ts, release_ts)` |
| `leg_assignments` | `leg_assignment_id` PK; UK (`duty_period_id`, `required_position_id`, `assignment_version`) | `status`: ACTIVE, COMPLETED, SUPERSEDED, FLAGGED, CANCELLED; the crew and leg are derived through FKs (3NF) |
| `absences` | `absence_id` PK; `report_ref` UK | `absence_type`: SICK, TRAINING, VACATION, OTHER; `end_ts > start_ts` |
| `roster_swaps` | `roster_swap_id` PK; `swap_ref` UK | `status`: PENDING, APPROVED, REJECTED, CANCELLED |
| `swap_items` | `swap_item_id` PK; UK (`roster_swap_id`, `outgoing_assignment_id`); partial UK (`replacement_assignment_id`) | replacement required when swap is approved; outgoing <> replacement |

### 5.2 Referential integrity

All 21 foreign keys use `ON UPDATE RESTRICT`. `ON DELETE RESTRICT` protects regulatory history (crew members, qualifications, duties, assignments, absences, swaps). `ON DELETE CASCADE` applies only to draft compositions (`flight_legs` of a flight, `required_positions` of a leg, `swap_items` of a swap, and the two `rank_position_eligibilities` FKs); PostgreSQL still blocks a cascade if a restricted child exists.

![Logical relational schema](diagrams/relational_schema.svg)

---

## 6. Physical DDL and Enforcement Architecture

`sql/01_schema.sql` is idempotent and runs on PostgreSQL 15+. It starts with `CREATE EXTENSION IF NOT EXISTS btree_gist`, drops functions and tables in dependency order (`DROP ... CASCADE`), then creates the 17 tables, constraints, triggers, functions and indexes.

### 6.1 Four-layer enforcement

| Layer | Mechanism | Rules | Failure behavior |
| --- | --- | --- | --- |
| 1 — Declarative DDL | PK, FK, UNIQUE, partial unique indexes, 41 CHECK, `EXCLUDE USING GIST` | R01, R02 overlap, R04 dates/categories, R09 self-swap | Hard reject (`SQLSTATE 23xxx`) |
| 2a — Guard triggers (`BEFORE`) | `trg_leg_assignments_unique_active_crew_leg`, `trg_leg_assignments_duty_window`, `trg_swap_items_integrity`, `trg_roster_swaps_approval_check` | R05 one active crew/leg, R06 duty containment, R09 swap integrity and approval | Hard reject (`23505`, `23514`) |
| 2b — Auto-flag triggers (`AFTER`) | `trg_absences_flag_future_assignments`, `trg_flight_legs_schedule_change_flag`, `trg_duty_periods_window_change_flag`, `trg_crew_qualifications_change_flag` | R08 sick calls, R10 schedule/duty/credential disruptions | Save and flag: ACTIVE assignments become FLAGGED; COMPLETED work stays untouched |
| 3 — Transactional validators | `fn_check_duty_rest_gap()`, `fn_check_assignment_eligibility()` (`STABLE`) | R01, R02, R04, R05, R06, R08 | Structured pass/fail diagnostics before confirmation |
| 4 — Compliance SQL | `sql/03_queries.sql` (MQ1–MQ3, EQ4–EQ9) | R02, R03, R04, R05, R07, R08, R09, R10 | Reporting and exception queues |

### 6.2 Index alignment

PostgreSQL indexes PK and UNIQUE columns automatically but not foreign keys. The DDL adds 20 non-PK/UK indexes: 1 GiST exclusion constraint index plus 19 explicit B-tree indexes (2 partial unique indexes and 17 performance indexes — for example `idx_flight_legs_aircraft_sched` for MQ1, `idx_crew_quals_active_expiry` for MQ3 and MQ1, `idx_duty_periods_crew_release` for the rest join, `idx_leg_assignments_req_pos_active` for MQ2, `idx_absences_crew_window` for EQ5). Full mapping is in `physical_ddl_and_defense_guide.md` §2.

![Constraint and trigger enforcement architecture](diagrams/constraint_trigger_architecture.svg)

---

## 7. Sample Data and Boundary Cases

`sql/02_seed_data.sql` is transactional (`BEGIN ... COMMIT`), idempotent (`TRUNCATE ... RESTART IDENTITY CASCADE` with explicit IDs) and inserts in five FK tiers. Row counts: ranks 9, airports 15, bases 5, crew_members 20, crew_positions 9, rank_position_eligibilities 14, aircraft_types 15, qualification_types 15, crew_qualifications 59, flights 17, flight_legs 20, required_positions 80, duty_periods 84, leg_assignments 78, absences 15, roster_swaps 6, swap_items 6.

| Edge case | Seed evidence | Observed outcome |
| --- | --- | --- |
| Rest below 12h | Crew 7 released 2026-12-13 07:30; Leg 3 departs 10:00 UTC (2.50h) | Excluded from MQ1 |
| Rest boundary pass | Crew 6 released 2026-12-12 14:30 → 19.50h rest before Leg 3 | Included in MQ1 |
| Expiring credential + later assignment | Crew 2 `MED-CL1` (exp 12-18 → Leg 17 on 12-22), Crew 6 `TR-B77W` (exp 12-20 → Leg 18 on 12-25), Crew 17 `SEP-GEN` (exp 12-28 → Leg 19 on 12-29) | 3 rows in MQ3 |
| Unfilled positions | Legs 3, 4, 6, 9, 13, 16, 19, 20 | MQ2: 15 rows, 17 open slots |
| Chained swaps | SW-2026-001 (v1 → v2) then SW-2026-002 (v2 → v3) | Assignments 1, 2 `SUPERSEDED`; 3 `ACTIVE`; EQ6 chain steps 1 and 2 |
| Sick-call auto-flag | Absence ABS-2026-001 (crew 15) overlaps Leg 6 | Assignment 27 set to `FLAGGED` by trigger |
| Monthly hour violation | Crews 18 and 19 in December 2026 | 111.25h and 109.00h vs 100h cap (EQ4) |
| Home-base mismatch | Crews 4, 10, 13, 14, 16 plus one-way sectors | 63 duties with departure and/or return mismatch (EQ7) |
| Renewals / revoked / inactive | Crews 1 and 3 overlapping renewals; crew 19 revoked `LANG-FR`; crew 20 inactive | Excluded from ACTIVE coverage, kept for audit |

![Test data insertion order DAG](diagrams/Test%20Data%20Dependency%20%26%20Insertion%20Order%20DAG.png)

---

## 8. SQL Queries and Compliance Results

`sql/03_queries.sql` contains 9 read-only queries against the 17-table schema. All time-relative queries take the audit anchor `as_of_date = 2026-12-12` from an inline `params` CTE. Full formatted outputs are in `outputs/query_results.txt` and were reproduced on 19 December 2026 with identical row counts.

| ID | Type | Purpose | Rules | Rows |
| --- | --- | --- | --- | ---: |
| MQ1 | Mandatory | Crew qualified for aircraft A (B77W) with ≥ 12h rest before leg L (Leg 3, LHR→JFK) | R02, R04, R05, R08 | 3 |
| MQ2 | Mandatory | Flight legs with missing required positions (`FLAGGED`/`SUPERSEDED`/`CANCELLED` do not count as filled) | R05 | 15 |
| MQ3 | Mandatory | Crew whose qualification expires within 30 days and who are assigned after expiry | R04 | 3 |
| EQ4 | Extended | Monthly cumulative duty-hour violations | R03 | 2 |
| EQ5 | Extended | Valid replacement candidates for sick-call absences | R02, R04, R05, R08 | 2 |
| EQ6 | Extended | Roster swap audit history with chained-swap depth | R09, R10 | 6 |
| EQ7 | Extended | Home-base departure and return compliance audit | R07 | 63 |
| EQ8 | Extended | Crew utilization by rank | R03 | 9 |
| EQ9 | Extended | Flagged assignment exception queue with absence evidence | R08, R10 | 1 |

**MQ1 result:** Leg 3 (MS 985, LHR→JFK, B77W, 2026-12-13 10:00 UTC) has open FO and FA slots. Candidates: crew 15 (FA, 19.50h rest, medical to 2027-02-15), crew 6 (FO, `TR-B77W` to 2026-12-20, 19.50h rest), crew 8 (FO, `TR-B77W` to 2027-02-01, no prior duty). Crew 7 is excluded with 2.50h rest.

**MQ2 result:** 15 understaffed (leg, position) rows over 8 legs (3, 4, 6, 9, 13, 16, 19, 20), 17 open slots in total. Leg 6 FA is open because assignment 27 is `FLAGGED`, not `ACTIVE`.

**MQ3 result:** crew 2 (`MED-CL1`, 6 days left, Leg 17 is 4 days past expiry), crew 6 (`TR-B77W`, 8 days left, Leg 18 is 5 days past expiry), crew 17 (`SEP-GEN`, 16 days left, Leg 19 is 1 day past expiry).

**EQ4 result:** crew 18 (111.25h, +11.25 over 100h) and crew 19 (109.00h, +9.00 over 100h) in 2026-12. **EQ5 result:** crew 18 and crew 19 are eligible replacements for assignment 27 (25.50h rest, valid medical, no conflicting duty or absence). **EQ6 result:** 6 swap rows; approved chain SW-2026-001 → SW-2026-002 shows v1 → v2 → v3. **EQ7 result:** 63 duties with mismatch (11 BOTH, 7 DEPARTURE_MISMATCH, 45 RETURN_MISMATCH). **EQ8 result:** FA rank has 5 active crew, 34 duties, 343.00h, rank 1; CPT, PUR, FO follow; five ranks have no crew. **EQ9 result:** one flagged assignment, id 27, crew 15, Leg 6, absence ABS-2026-001.

![Query join and relational algebra flow](diagrams/query_join_relational_algebra_flow.svg)

---

## 9. Problems Faced Log (Summary)

The full log is `docs/problems_faced_log.md` with root cause, fix and lesson for each entry.

| # | Problem | Fix | Lesson |
| --- | --- | --- | --- |
| P1 | Rank ↔ position was drawn `1 : N` although the rules are M:N | Added `rank_position_eligibilities` with composite PK | Read each two-sentence rule in both directions |
| P2 | PostgreSQL cannot build the cross-table partial unique index for R05 | `BEFORE` trigger raises `23505`; no duplicated FKs | Keep 3NF when the engine cannot express a constraint declaratively |
| P3 | Hard-rejecting `< 12h` rest and expired credentials blocked audit and tests | Split into hard DDL, validators, auto-flag triggers and queries | Separate "impossible fact" from "policy violation" |
| P4 | Swap approval-completeness trigger fired during seeding | Split into approval `BEFORE UPDATE` trigger and item integrity trigger | Fire on the transition that makes the rule true |
| P5 | Seed script and edge-case tests still used the old 13-table schema | Reconciled seed; rewrote `tests/edge_case_tests.sql`; added `tests/run_full_pipeline.sh` | Run the full pipeline after every schema change |
| P6 | T24a expected `foreign_key_violation` for an `ON DELETE RESTRICT` error | Catch `restrict_violation` (`23001`) | Catch the exact SQLSTATE |
| P7 | MQ2 counted non-ACTIVE placements as filled; MQ3 used the wrong expiry window and states | Filter `status = 'ACTIVE'`; open-closed 30-day window; live states only | Define state filters before aggregates |

---

## 10. End-to-End Database Reproduction Evidence

On 19 December 2026 the whole database was rebuilt from an empty instance and verified. `psql` was not installed on the build machine, so the same SQL files ran on PGlite 0.6.3 (PostgreSQL 19.0 compiled to WebAssembly) with the `btree_gist` extension loaded. No SQL file was changed for this run.

Pipeline (see `tests/run_full_pipeline.sh` and the activity diagram):

1. Apply `sql/01_schema.sql` → clean, 17 tables, 8 triggers, 10 PL/pgSQL functions, 21 FKs, 1 exclusion constraint.
2. Apply `sql/02_seed_data.sql` → clean, row counts match the documented dataset; re-run gives identical counts (idempotent); 75 `ACTIVE`, 1 `FLAGGED`, 2 `SUPERSEDED`; zero broken FKs; zero unintended `< 12h` gaps.
3. Run `sql/03_queries.sql` → 9 of 9 result sets, row counts 3, 15, 3, 2, 2, 6, 63, 9, 1 (identical to `outputs/query_results.txt`); MQ2 open slots = 17; repeated run gives identical output.
4. Run `tests/ddl_verification_tests.sql` → all assertions T01–T24 passed inside `BEGIN ... ROLLBACK`; row counts unchanged.
5. Run `tests/edge_case_tests.sql` → negative tests 2–5 rejected as designed; boundary checks 6–7 return the expected values (assignment 27 `FLAGGED`, 3 expiring qualifications, crew 7 rest 2.50h, chained swaps, 15 understaffed / 17 slots); rolled back; row counts unchanged.

Result: **ALL CHECKS PASSED** — see `outputs/e2e_reproduction_log.txt`.

![End-to-end build and verification pipeline](diagrams/build_verification_pipeline.svg)

---

## 11. Surprise Change Request Readiness

Full live DDL playbooks are in `physical_ddl_and_defense_guide.md` §3 and `defense_readiness.md` §1.

| CR | Prompt | New / altered objects | Main query impact | Risk |
| --- | --- | --- | --- | --- |
| CR-1 | Reserve / standby shifts count toward duty | `duty_types` (new), `duty_periods` (`duty_type_id`, `standby_base_id`) | MQ1 prefers standby crew; EQ4 applies `credit_factor` | High |
| CR-2 | Aircraft sub-type cross-qualifications | `aircraft_type_cross_qualifications` (new) | MQ1 / MQ3 use cross-qualification match | High |
| CR-3 | International rest differentials | `airports.country_code`, `rest_policies` (new) | `fn_check_duty_rest_gap` and MQ1 read policy rest hours | Medium |
| CR-4 | Route language coverage matrix | `leg_language_requirements` (new; `proficiency_level` already exists) | New coverage check; MQ1 / MQ2 unchanged | Low |
| CR-5 | Multi-day pairing home-base rule | `pairings` (new), `duty_periods.pairing_id` NULL | EQ7 evaluated per pairing | Medium |

Four-step live answer: (1) rule and tables, (2) safe DDL pattern (new lookup/associative table, nullable FK or DEFAULT, CHECK last), (3) trigger/function/query that changes, (4) run the DDL on the populated database and re-run the 9 queries with zero errors. Never drop a column in the exam.

![Surprise business rule impact matrix](diagrams/surprise_business_rule_impact_matrix.svg)

---

## 12. Defense Walkthrough

The 33-minute presentation path is on `defense_walkthrough_map.svg`: (1) problem and scope, 2 min; (2) conceptual E-R and 3NF proofs, 4 min; (3) logical schema and keys, 3 min; (4) physical DDL and protection layers with a live run, 4 min; (5) seed data and boundary cases, 3 min; (6) compliance queries and results, 4 min; (7) problems log and end-to-end evidence, 3 min; (8) surprise change and oral Q&A across all six members, 10 min. Dry-run questions with model answers for each member are in `defense_readiness.md` §2.

![Executive presentation and defense walkthrough map](diagrams/defense_walkthrough_map.svg)

---

## 13. Repository Structure and Reproduction Commands

```text
airline-roster-db/
├── docs/
│   ├── solution_document.pdf            # this document (compiled by Mostafa)
│   ├── solution_document.md             # source of the PDF
│   ├── problems_faced_log.md            # P1–P7 (Mostafa)
│   ├── defense_readiness.md             # surprise matrix + dry-run Q&A (Mostafa)
│   ├── requirements_analysis.md         # Youssef Mohamed
│   ├── conceptual_er_model.md           # Saeed
│   ├── normalization.md                 # Saeed
│   ├── logical_relational_schema.md     # Shehab
│   ├── physical_ddl_and_defense_guide.md# Shehab
│   ├── sql_queries_and_validation.md    # Youssef Eid
│   └── diagrams/                        # SVG/PNG diagrams + Mermaid sources in src/
├── sql/
│   ├── 01_schema.sql                    # 17-table 3NF DDL
│   ├── 02_seed_data.sql                 # seed data + boundary cases
│   └── 03_queries.sql                   # 3 mandatory + 6 extended queries
├── outputs/
│   ├── query_results.txt                # logged query output
│   └── e2e_reproduction_log.txt         # 19 Dec end-to-end run (Mostafa)
└── tests/
    ├── run_full_pipeline.sh             # one-command pipeline (Mostafa)
    ├── ddl_verification_tests.sql       # T01–T24 rolled-back suite
    └── edge_case_tests.sql              # boundary + negative suite (aligned to 17-table schema)
```

Reproduction with PostgreSQL 15+ and `psql`:

```bash
psql -U postgres -c "CREATE DATABASE airline_roster_db;"
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f sql/02_seed_data.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f sql/03_queries.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f tests/ddl_verification_tests.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f tests/edge_case_tests.sql
```

Or the single command: `bash tests/run_full_pipeline.sh airline_roster_db`.

Run with `SET TIME ZONE 'UTC'` so timestamp text matches `outputs/query_results.txt`.

---

*End of Solution Document — Legal to Fly: Airline Crew Rostering, 19 December 2026.*

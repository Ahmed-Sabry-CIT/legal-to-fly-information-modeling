# Legal to Fly — SQL Query Engineering & Compliance Validation (Days 8–9)

**Prepared by** Youssef Eid Helal  
**Student ID** 931250648  
**Role** SQL Query Engineering & Compliance Validation Lead  
**Deadline** 11 December 2026  
**Target RDBMS** PostgreSQL 15+ (validated on PostgreSQL 17.7)  
**Audit anchor (as_of_date)** 2026-12-12 (roster freeze date of the seeded dataset)

This module delivers the runnable compliance query suite, the logged execution output, and the three assigned diagrams. Every query is written against the 17-table Gate 2 schema ([01_schema.sql](../sql/01_schema.sql)) and the Gate 3 seed dataset ([02_seed_data.sql](../sql/02_seed_data.sql)).

---

## 1. Deliverables

| # | Deliverable | Path |
| --- | --- | --- |
| 1 | Runnable SQL query script — 3 mandatory + 6 extended queries (9 total) | [sql/03_queries.sql](../sql/03_queries.sql) |
| 2 | Logged execution output (all 9 queries, formatted result sets) | [outputs/query_results.txt](../outputs/query_results.txt) |
| 3 | Query Join & Relational Algebra Execution Flow (MQ1–MQ3) | [docs/diagrams/query_join_relational_algebra_flow.svg](diagrams/query_join_relational_algebra_flow.svg) · [source](diagrams/src/query_join_relational_algebra_flow.mmd) |
| 4 | UML Sequence Diagram — Roster Change & Rule Validation Workflow | [docs/diagrams/roster_change_rule_validation_sequence.svg](diagrams/roster_change_rule_validation_sequence.svg) · [source](diagrams/src/roster_change_rule_validation_sequence.mmd) |
| 5 | Rest-Window & Qualification Expiry Interval Logic Diagram | [docs/diagrams/rest_window_expiry_interval_logic.svg](diagrams/rest_window_expiry_interval_logic.svg) · [source](diagrams/src/rest_window_expiry_interval_logic.mmd) |
| 6 | Seed dataset aligned to the 17-table schema (execution prerequisite) | [sql/02_seed_data.sql](../sql/02_seed_data.sql) |

### Reproduce the results from scratch

```bash
psql -v ON_ERROR_STOP=1 -U postgres -c "CREATE DATABASE airline_roster_db;"
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/sql/01_schema.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/sql/02_seed_data.sql
psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/sql/03_queries.sql
```

* Run the session in UTC (`SET TIME ZONE 'UTC';`) so text rendering of timestamps matches the log.
* All queries are read-only `SELECT` statements. They can run in one batch, in pgAdmin, or one at a time.
* Time-relative queries take their reference date from an inline `params` CTE. Change the single literal (`DATE '2026-12-12'`, or `target_leg_id` / `aircraft_code` in MQ1) to evaluate another day, aircraft, or leg without editing any join logic.

---

## 2. Seeded Dataset Summary (Execution Inputs)

The seed script was reconciled with the 17-table schema (it previously referenced the superseded 13-table `crew_rostering` schema) while preserving every planned edge case. It is transactional (`BEGIN … COMMIT`) and idempotent (`TRUNCATE … RESTART IDENTITY CASCADE` followed by explicit IDs and sequence synchronisation).

| Table | Rows | Table | Rows |
| --- | ---: | --- | ---: |
| `ranks` | 9 | `crew_qualifications` | 59 |
| `airports` | 15 | `flights` | 17 |
| `bases` | 5 | `flight_legs` | 20 |
| `crew_members` | 20 | `required_positions` | 80 |
| `crew_positions` | 9 | `duty_periods` | 84 |
| `rank_position_eligibilities` | 14 | `leg_assignments` | 78 |
| `aircraft_types` | 15 | `absences` | 15 |
| `qualification_types` | 15 | `roster_swaps` / `swap_items` | 6 / 6 |

Engineered boundary cases live in the data (all verified after execution):

| Edge case | Seed evidence | Observed trigger/query outcome |
| --- | --- | --- |
| Rest < 12h | Crew 7 duty 8 releases 2026-12-13 07:30; Leg 3 departs 10:00 | Gap 2.50h → excluded from MQ1 |
| Rest boundary | Crew 6 prior release 2026-12-12 14:30 before Leg 3 | Gap 19.50h → included in MQ1 |
| Qualification expiring ≤ 30d + assigned after expiry | Crew 2 `MED-CL1` exp 12-18 → Leg 17 on 12-22; Crew 6 `TR-B77W` exp 12-20 → Leg 18 on 12-25; Crew 17 `SEP-GEN` exp 12-28 → Leg 19 on 12-29 | 3 rows in MQ3 |
| Unfilled positions | Legs 3, 4, 6, 9, 13, 16, 19, 20 (incl. DRAFT legs 16 & 20) | MQ2: 15 understaffed (leg, position) rows / 17 open slots |
| Chained swaps | `SW-2026-001` (v1→v2) then `SW-2026-002` (v2→v3) | Assignments 1, 2 `SUPERSEDED`; 3 `ACTIVE`; chain depth 1→2 in EQ6 |
| Sick call auto-flagging | Absence `ABS-2026-001` (crew 15) overlaps Leg 6 | Assignment 27 set to `FLAGGED` by `trg_absences_flag_future_assignments`; preserved for EQ5/EQ9 |
| Monthly duty-hour violation | Extra 13h duties for crews 18 and 19 in December 2026 | 111.25h and 109.00h vs 100h cap → EQ4 |
| Home-base mismatch | Crews 4 (DXB) and 10 (LHR) flying CAI-based duties; crew 14 (DXB) on Leg 16 CAI→FRA | 63 duties with departure and/or return mismatch in EQ7 |
| Overlapping renewals / revoked credential / inactive crew | Crews 1 & 3 overlapping renewals; crew 19 `LANG-FR` REVOKED; crew 20 `is_active = FALSE` | Excluded from ACTIVE coverage checks; retained for audit |
| Unintended overlaps | All consecutive duties checked after seeding | 0 duties with an unintended <12h rest gap; GiST exclusion enforced |

---

## 3. Query Catalogue and Verified Results

All nine statements executed successfully on PostgreSQL 17.7 with zero errors. Full tabular output is in [outputs/query_results.txt](../outputs/query_results.txt).

| ID | Type | Query purpose | Rules | Key SQL techniques | Rows |
| --- | --- | --- | --- | --- | ---: |
| **MQ1** | Mandatory | Crew qualified for aircraft A (B77W) with ≥ 12h rest before leg L (Leg 3, LHR→JFK) | R02, R04, R05, R08 | Parameters CTE, open-slot aggregate, eligibility joins, `LEFT JOIN LATERAL` latest valid credential, 3 anti-joins, rest computation | **3** |
| **MQ2** | Mandatory | Flight legs with missing required positions | R05 | `LEFT JOIN`, `COUNT(...) FILTER (WHERE status='ACTIVE')`, `HAVING min_count - filled > 0`, `ARRAY_AGG` | **15** |
| **MQ3** | Mandatory | Crew whose qualification expires within 30 days and who are assigned after expiry | R04 | Two CTE branches (`expiring`, `assigned_after`), theta join on UTC departure date > expiry date | **3** |
| **EQ4** | Extended | Monthly cumulative duty-hour violations | R03 | Calendar-month grouping, `SUM(EXTRACT(EPOCH FROM release - report)/3600)`, policy threshold filter | **2** |
| **EQ5** | Extended | Valid replacement candidates for sick-call absences | R02, R04, R05, R08 | Flagged-assignment vacancy discovery, eligibility + credential laterals, rest + absence + duty + active-leg anti-joins | **2** |
| **EQ6** | Extended | Roster swap audit history with chained-swap depth | R09, R10 | `WITH RECURSIVE` swap chain traversal (outgoing → replacement → next outgoing) | **6** |
| **EQ7** | Extended | Home-base departure and return compliance audit | R07 | Window functions `ROW_NUMBER()` per duty to isolate first departure and last arrival, mismatch classification | **63** |
| **EQ8** | Extended | Crew utilization by rank | R03 | Multi-CTE rollup, `LEFT JOIN` to include unused ranks, `DENSE_RANK()` | **9** |
| **EQ9** | Extended | Flagged assignment exception queue with absence evidence | R08, R10 | Filtered projection with optional overlapping-absence evidence (`LEFT JOIN` on interval overlap) | **1** |

### 3.1 MQ1 — Qualified and Rested Replacement Candidates

**Answer for the seeded scenario:** Leg 3 (MS 985, LHR→JFK, B77W, departs 2026-12-13 10:00 UTC) has two open slots (FO ×1, FA ×1). Candidates:

| Open position | Crew | Evidence |
| --- | --- | --- |
| FA | Crew 15 — FA. Nourhan Adel | Medical valid to 2027-02-15; last duty released 2026-12-12 14:30 → 19.50h rest |
| FO | Crew 6 — FO. Omar Farouk | `TR-B77W` valid to 2026-12-20 (covers leg), medical valid; 19.50h rest |
| FO | Crew 8 — FO. Salma Hegazy | `TR-B77W` + medical valid; no prior duty → unlimited rest |

**Why other B77W-rated pilots are excluded:** Crew 7 (qualified, but only 2.50h rest after Leg 2), Crew 2 (CPT rank not eligible for FO seat; also 2.50h rest after Leg 2), Crew 1 & 3 (CPT rank not eligible for the open FO seat), Crew 4 (already ACTIVE on Leg 3), Crew 9 (holds A320 only, no B77W rating), Crew 10 (duty 17 overlaps Leg 3 window). Cabin candidates 16, 17, 18, 19 are excluded by existing placement, overlapping duty (rest 2.5h/8.5h), or overlap; Crew 20 is inactive.

**Relational algebra:**
`π[leg, slot, crew, rest] ( σ[rest ≥ 12h] ( open_slots ⋈ RPE ⋈ σ[is_active]crew ⋈ TR ⋈ MED ⟕ last_duty ⟖ absences ⟖ duties ⟖ active_leg_assignments ) )`

**Indexes exercised:** `idx_flight_legs_aircraft_sched`, `idx_leg_assignments_req_pos_active`, `idx_crew_quals_active_expiry`, `idx_crew_quals_crew_type_expiry`, `idx_duty_periods_crew_release`, `idx_absences_crew_window`, `idx_crew_members_rank_id`.

### 3.2 MQ2 — Understaffed Flight Legs

Returns **15 understaffed (leg, position) rows across 8 legs**; the `missing_count` column sums to **17 open slots** (leg 13: 2, leg 16: 4, leg 20: 4, and 7 single-slot rows). The 15 rows are listed below:

| Leg | Flight / route | Date (UTC) | Status | Missing |
| --- | --- | --- | --- | --- |
| 3 | MS 985 LHR→JFK | 2026-12-13 10:00 | PUBLISHED | FO ×1, FA ×1 |
| 4 | MS 910 CAI→DXB | 2026-12-13 14:00 | PUBLISHED | FA ×1 |
| 6 | MS 799 CAI→CDG | 2026-12-14 09:00 | PUBLISHED | FA ×1 (crew 15's seat is FLAGGED, not ACTIVE) |
| 9 | MS 731 CAI→IST | 2026-12-15 11:00 | PUBLISHED | FO ×1, FA ×1 |
| 13 | MS 964 CAI→HND | 2026-12-18 01:00 | PUBLISHED | FA ×2 |
| 16 | MS 721 CAI→FRA | 2026-12-20 08:00 | DRAFT | CPT ×1, FO ×1, FA ×2 |
| 19 | MS 800 CAI→CDG | 2026-12-29 09:00 | PUBLISHED | FA ×1 |
| 20 | MS 785 CAI→AMM | 2026-12-23 07:00 | DRAFT | CPT ×1, FO ×1, PUR ×1, FA ×1 |

`FLAGGED`, `SUPERSEDED` and `CANCELLED` rows never count as filled seats. Cancelled/completed legs are excluded from the action queue.

### 3.3 MQ3 — 30-Day Qualification Expiry Alert

Anchor `as_of_date = 2026-12-12`; alert window `(2026-12-12, 2027-01-11]`.

| Crew | Qualification | Expiry | Days left | Assigned leg | Departure (UTC) | Days past expiry |
| --- | --- | --- | ---: | --- | --- | ---: |
| 2 — Capt. Hany Abdel-Rahman | `MED-CL1` Class 1 Medical | 2026-12-18 | 6 | 17 (CAI→LHR) | 2026-12-22 08:00 | +4 |
| 6 — FO. Omar Farouk | `TR-B77W` B777-300ER Type Rating | 2026-12-20 | 8 | 18 (CAI→DXB) | 2026-12-25 10:00 | +5 |
| 17 — FA. Khaled Mostafa | `SEP-GEN` Annual SEP | 2026-12-28 | 16 | 19 (CAI→CDG) | 2026-12-29 09:00 | +1 |

Whole-leg convention: a credential covers a leg when `issue_date ≤ dep_date_utc AND expiry_date ≥ arr_date_utc`; an assignment is past expiry when `leg sched_dep_utc date > expiry_date`. Renewal history is retained (crews 1 and 3 hold overlapping ACTIVE renewals; crew 19's revoked `LANG-FR` is excluded because `status <> 'ACTIVE'`).

### 3.4 EQ4 — Monthly Cumulative Duty-Hour Violations

Policy assumption (pending client confirmation, Q3): **100.00 duty hours per crew member per calendar month (UTC)**, measured as `release_ts − report_ts` over `ACTIVE` and `COMPLETED` duties.

| Crew | Month | Duties | Total hours | Excess over cap |
| --- | --- | ---: | ---: | ---: |
| 18 — FA. Yasmin Fouad | 2026-12 | 10 | 111.25 | +11.25 |
| 19 — FA. Amr El-Din | 2026-12 | 10 | 109.00 | +9.00 |

All other crew members remain below the cap; the cap literal is isolated in the `params` CTE for easy replacement once the client supplies the regulatory figure.

### 3.5 EQ5 — Valid Replacement Candidates for Sick Calls

Vacancy discovered from the R08 auto-flag: absence `ABS-2026-001` (crew 15, 2026-12-14 00:00 → 12-15 23:59) overlaps Leg 6 (CAI→CDG, 2026-12-14 09:00 UTC, FA slot, assignment 27 `FLAGGED`).

| Candidate | Last prior duty release (UTC) | Rest before leg | Medical expiry | Result |
| --- | --- | ---: | --- | --- |
| 18 — FA. Yasmin Fouad | 2026-12-13 07:30 | 25.50h | 2027-09-01 | ELIGIBLE |
| 19 — FA. Amr El-Din | 2026-12-13 07:30 | 25.50h | 2027-10-01 | ELIGIBLE |

Excluded: crew 15 (absent), crew 16 (already ACTIVE on Leg 6), crew 17 (last release 2026-12-14 00:30 → 8.50h rest < 12h), crew 20 (inactive). The FA position has `requires_type_rating = FALSE`, so the type-rating lateral is satisfied vacuously while the medical check still applies (demonstrated by the `LEFT JOIN LATERAL` design).

### 3.6 EQ6 — Roster Swap Audit History (Chained Swaps Included)

| Swap | Status | Step | Leg / position | Outgoing | Replacement |
| --- | --- | ---: | --- | --- | --- |
| `SW-2026-001` | APPROVED | 1 | Leg 1 CPT | Capt. Tarek, v1 `SUPERSEDED` | Capt. Nadia, v2 `SUPERSEDED` |
| `SW-2026-002` | APPROVED | 2 | Leg 1 CPT | Capt. Nadia, v2 `SUPERSEDED` | Capt. Karim, v3 `ACTIVE` |
| `SW-2026-003` | PENDING | 1 | Leg 11 FA | FA. Yasmin, v1 `ACTIVE` | NULL |
| `SW-2026-004` | REJECTED | 1 | Leg 2 FO | FO. Youssef, v1 `ACTIVE` | NULL |
| `SW-2026-005` | PENDING | 1 | Leg 11 PUR | Purser Dina, v1 `ACTIVE` | NULL |
| `SW-2026-006` | REJECTED | 1 | Leg 14 FO | FO. Layla, v1 `ACTIVE` | NULL |

The recursive CTE anchors on outgoing assignments that were never produced as a replacement, then walks `replacement_assignment_id → outgoing_assignment_id`. This proves the full v1→v2→v3 lineage is retained and approved swaps are immutable (enforced by `trg_swap_items_integrity` / `trg_roster_swaps_approval_check`).

### 3.7 EQ7 — Home-Base Departure and Return Compliance

Every duty with live placements is evaluated on its first departure airport and last arrival airport against the crew member's home base airport. Result: **63 duties** carry at least one mismatch — 11 are `BOTH`, 7 are `DEPARTURE_MISMATCH`, 45 are `RETURN_MISMATCH`. The largest group is expected in this dataset: one-way international sectors (e.g., CAI→LHR) end away from base and are legal only under a multi-day pairing policy (client Q5 / CR-5 playbook). Outstation-based crews produce the clearest operational exceptions, for example:

* Crew 4 (DXB base) — duty 72 Leg 1 (CAI→LHR) and duty 37 Leg 11 (LHR→CAI): `BOTH`.
* Crew 10 (LHR base) — duty 38 Leg 11 (LHR→CAI): `RETURN_MISMATCH`; duties 17 (L4+L5 CAI→DXB→CAI) and 50 (JFK→CAI): `BOTH`.
* Crew 14 (DXB base) — duty 58 Leg 16 (CAI→FRA, DRAFT): `BOTH`.

### 3.8 EQ8 — Crew Utilization by Rank (December 2026)

| Rank | Active crew | Duties | Duty hours | Avg hours/duty | Leg placements | Utilization rank |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| FA — Flight Attendant | 5 | 34 | 343.00 | 10.09 | 22 | 1 |
| CPT — Captain | 5 | 18 | 152.00 | 8.44 | 18 | 2 |
| PUR — Cabin Purser | 4 | 17 | 142.00 | 8.35 | 19 | 3 |
| FO — First Officer | 5 | 14 | 119.50 | 8.54 | 16 | 4 |
| SFO / SO / SCC / SFA / FAS | 0 | 0 | 0.00 | 0.00 | 0 | 5 (tie) |

The FA total is pushed up by crews 18 and 19 (the EQ4 violators), which links utilization reporting directly to the hour-cap audit.

### 3.9 EQ9 — Flagged Assignment Exception Queue

One row: assignment 27, crew 15 (FA. Nourhan Adel), Leg 6 (MS 799, CAI→CDG), duty 23, `FLAGGED`, with overlapping absence `ABS-2026-001` (`SICK`, 2026-12-14 00:00 → 2026-12-15 23:59 UTC). This is the direct cross-check of the R08 auto-flag trigger and feeds the EQ5 replacement search.

---

## 4. Validation Evidence

| Check | Method | Result |
| --- | --- | --- |
| Schema applies cleanly | `01_schema.sql` executed on empty database (PostgreSQL 17.7) | Pass — 17 tables, 8 triggers, 2 functions, GiST exclusion |
| Seed executes with zero errors | `02_seed_data.sql` executed after schema | Pass — all 17 tables populated |
| Seed is idempotent | `02_seed_data.sql` re-executed on populated database | Pass — identical row counts |
| Trigger side effects are exactly as designed | Inspect non-ACTIVE assignments after seeding | Assignments 1, 2 `SUPERSEDED`; assignment 27 `FLAGGED`; none else |
| No unintended rest violations | Consecutive `ACTIVE`/`COMPLETED` duties per crew checked for gaps < 12h | 0 violations |
| All queries execute without error | `03_queries.sql` executed as one batch | Pass — 9 of 9 result sets returned |
| MQ2 totals are consistent | Sum of `missing_count` in `outputs/query_results.txt` | Pass — 15 rows, 17 open slots, 8 legs |
| SQL portability | `03_queries.sql` contains plain SQL only (no psql meta-commands outside comments) | Ready for `psql -v ON_ERROR_STOP=1 -f` |
| Results are deterministic | Batch executed repeatedly; output hash compared | Identical output |
| Cross-query consistency | MQ1 excludes crew 7 (2.5h) ↔ EQ5 excludes crew 17 (8.5h); EQ9 flagged assignment 27 ↔ MQ2 Leg 6 FA shortage ↔ EQ5 candidate search; MQ3 rows match seeded expiry cases | Consistent |

---

## 5. Assigned Diagrams

1. **Query Join & Relational Algebra Execution Flow — MQ1, MQ2, MQ3**  
   [query_join_relational_algebra_flow.svg](diagrams/query_join_relational_algebra_flow.svg)  
   Three panels, one per mandatory query. Each panel numbers the execution stages from parameter selection through joins, aggregation, anti-joins, rest/expiry filtering, and final projection, and states the relational algebra expression alongside the measured row counts.

2. **UML Sequence Diagram — Roster Change & Rule Validation Workflow**  
   [roster_change_rule_validation_sequence.svg](diagrams/roster_change_rule_validation_sequence.svg)  
   Four flows across seven lifelines (Operations Planner, Roster API/Transaction, PostgreSQL Tables, BEFORE Guard Triggers, Validation Functions, AFTER Auto-Flag Triggers, `03_queries.sql`): pre-publication leg assignment, chained swap approval, sick-call absence and replacement search, and schedule/credential disruption with compliance reporting. Solid arrows are calls; dashed arrows are returns.

3. **Rest-Window & Qualification Expiry Interval Logic**  
   [rest_window_expiry_interval_logic.svg](diagrams/rest_window_expiry_interval_logic.svg)  
   (1) R02 rest timeline comparing the PASS case (crew 6, 19.50h) against the FAIL case (crew 7, 2.50h) before Leg 3, with the 12h00m/11h59m boundary rule; (2) half-open `[start, end)` overlap semantics, touching-endpoint legality, and the enforcement-mechanism matrix; (3) credential validity and the 30-day expiry alert window with the three MQ3 violations plotted on a calendar axis.

Mermaid sources for all three diagrams are stored in [docs/diagrams/src/](diagrams/src/) next to the existing diagram sources.

---

## 6. Assumptions and Notes for the Defense

| Topic | Assumption used in the queries | Where it appears |
| --- | --- | --- |
| Audit anchor date | 2026-12-12 (roster freeze) so results are repeatable; change the literal in the `params` CTE for other dates | MQ3, EQ4 |
| Target leg and aircraft | Leg 3 (LHR→JFK) and B77W, chosen because its FO seat is unfilled | MQ1 (`params` CTE) |
| Rest measurement for candidates | `leg.sched_dep_ts − last prior duty release_ts ≥ 12h`; a candidate with no prior duty has unrestricted rest | MQ1, EQ5 |
| Monthly duty cap | 100.00 hours per calendar month (UTC), pending client confirmation of R03 numerical limits | EQ4 |
| Qualification day cutoff | Full-leg rule using UTC calendar dates: rating and medical must satisfy `issue_date ≤ dep_date_utc` and `expiry_date ≥ arr_date_utc` | MQ1, MQ3, EQ5 |
| Home-base scope | R07 draft treats each duty as starting and ending at the home base; multi-day pairing scope is deferred to CR-5 (Q5) | EQ7 |
| Language coverage | Route language minimums are not yet modeled (CR-4 playbook); EQ5 checks credentials required by the position catalog | EQ5 |
| Revoked/suspended credentials | Only `status = 'ACTIVE'` rows provide coverage; revoked rows remain auditable (`revoked_ts`) | MQ1, MQ3, EQ5 |
| MQ3 alert window | Only credentials with `as_of_date < expiry_date ≤ as_of_date + 30` are alerted; credentials already expired before `as_of_date` are outside the forward-looking 30-day alert. MQ3 also does not filter `crew_members.is_active`, so it still reports a live assignment held by an inactive crew member as a violation to fix | MQ3 |
| MQ3 assignment scope | Live assignments only (`ACTIVE`, `FLAGGED`, `COMPLETED`); `SUPERSEDED` and `CANCELLED` placements are excluded because they no longer represent a crew member flying the leg | MQ3 |
| Swap chain recursion | EQ6 assumes the swap history is acyclic (enforced by the swap integrity triggers in the seeded data); if a cycle were ever introduced, the recursive CTE would not terminate — add a `CYCLE` clause or a depth limit before loading cyclic data | EQ6 |
| Execution environment note | Queries were executed with PostgreSQL 17.7 through a Node PostgreSQL client because `psql` was not installed in the build environment; the script uses plain SQL and is ready for the `psql -v ON_ERROR_STOP=1 -f` command shown above | Reproduce section |

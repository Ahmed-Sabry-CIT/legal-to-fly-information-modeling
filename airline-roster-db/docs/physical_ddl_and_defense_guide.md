# Legal to Fly — Physical DDL Architecture & Surprise Change Defense Guide (Days 10–11)

**Prepared by** Shehab Hossam El-Din Helmy Mohamed  
**Student ID** 931230153  
**Role** Logical Schema & Physical DDL Engineering Lead  
**Dates** 12–13 December 2026

This engineering specification documents the physical enforcement architecture implemented in [01_schema.sql](../sql/01_schema.sql), explains the indexing strategy supporting compliance queries, logs key DDL modeling problems solved for the team's Problems Faced Log, and provides a complete **Surprise Change Request Playbook** aligned with [schema_change_impact_map.svg](diagrams/schema_change_impact_map.svg) for the **December 19, 2026** oral defense.

---

## 1. Four-Layer Defense-in-Depth Enforcement Architecture

Visual reference: [Physical Database Constraint & Trigger Enforcement Architecture](diagrams/constraint_trigger_architecture.svg) ([Mermaid source](diagrams/src/constraint_trigger_architecture.mmd)).

Rather than forcing every business rule into row-level `CHECK` constraints (explicitly rejected in [requirements_analysis.md](requirements_analysis.md)) or leaving safety invariants solely to application code, the physical database partitions rules `R01`–`R10` across **four strictly separated enforcement layers**:

| Layer | PostgreSQL Mechanism | Rules Enforced | Exact Physical Objects in `01_schema.sql` | Failure Behavior |
| --- | --- | --- | --- | --- |
| **Layer 1: Declarative DDL** | `PRIMARY KEY`, `FOREIGN KEY`, `UNIQUE`, Partial `UNIQUE INDEX`, `CHECK`, `EXCLUDE USING GIST` | `R01`, `R02` (overlap), `R04` (category/dates), `R09` (no self-swap, 0..1 replacement) | 17 PKs, 21 FKs, 15 `UNIQUE` constraints, 2 partial unique indexes, 41 `CHECK` constraints, `ex_duty_periods_no_overlap` | **Hard Reject** (`SQLSTATE 23xxx`) — structurally impossible facts never enter the database. |
| **Layer 2a: Guard Triggers** | `BEFORE INSERT / UPDATE / DELETE` PL/pgSQL triggers | `R05` (unique active crew/leg), `R06` (duty containment), `R09` (swap leg-position match, approval completeness & full approved-swap immutability blocking `DELETE`, status downgrade, and item mutation) | `trg_leg_assignments_unique_active_crew_leg`, `trg_leg_assignments_duty_window`, `trg_swap_items_integrity`, `trg_roster_swaps_approval_check` | **Hard Reject** (`23505` / `23514`) — enforces cross-table invariants without denormalizing 3NF. |
| **Layer 2b: Auto-Flagging Triggers** | `AFTER INSERT / UPDATE / DELETE` PL/pgSQL triggers | `R08` (sick calls), `R10` (schedule, duty & credential update/deletion disruptions) | `trg_absences_flag_future_assignments`, `trg_flight_legs_schedule_change_flag`, `trg_duty_periods_window_change_flag`, `trg_crew_qualifications_change_flag` | **Save & Flag** — operational disruption facts are recorded promptly; impacted future `'ACTIVE'` assignments transition to `'FLAGGED'` while `'DEPARTED'`/`'COMPLETED'` work stays untouched. |
| **Layer 3: Transactional Validators** | `STABLE` PL/pgSQL functions invoked inside confirmation / approval transactions | `R01` (active crew), `R02` (12h rest on both sides), `R04` (type rating & medical), `R05` (rank eligibility), `R06` (duty window), `R08` (absence check) | `fn_check_duty_rest_gap()`, `fn_check_assignment_eligibility()` | **Structured Pass/Fail Diagnostic** — blocks publication/swap approval in transactions while allowing deliberate `<12h` rest and expiry boundary records to be stored and audited. |
| **Layer 4: Compliance & Audit SQL** | Verified analytical `SELECT` queries (`03_queries.sql`) | `R02`, `R03`, `R04` (30-day alert), `R05` (vacancies), `R07` (home base), `R08`, `R09`, `R10` | Mandatory Queries #1–#3 + 5 extended compliance/analytics queries | **Reporting & Exception Queues** — surfaces vacancies, expiring credentials, cumulative hours, home-base mismatches, and replacement candidates. |

### Why Layer Separation Matters During Live Operations & Testing

- **Non-overlapping duties (`ex_duty_periods_no_overlap`) vs. `< 12h` rest (`fn_check_duty_rest_gap`):** A crew member physically cannot work two overlapping duties simultaneously, so GiST exclusion hard-blocks overlaps using half-open `[report_ts, release_ts)`. Conversely, a flight delay can legitimately compress elapsed rest below 12 hours (e.g., 11h59m), which must be recorded, flagged, and surfaced by compliance queries rather than silently dropped.
- **Preserving 3NF via `BEFORE` Trigger (`R05`):** Enforcing "at most one active placement per crew member and leg" via a PostgreSQL partial unique index would require duplicating `crew_member_id` and `flight_leg_id` onto `leg_assignments`, creating update anomalies and violating 3NF. `trg_leg_assignments_unique_active_crew_leg` enforces the exact invariant across `duty_periods` and `required_positions` with zero redundancy.

---

## 2. Physical Indexing Strategy & Query Alignment

PostgreSQL automatically creates B-tree indexes for `PRIMARY KEY` and `UNIQUE` constraints, but **does not automatically index foreign keys**. The index suite in `01_schema.sql` eliminates redundant leading-column duplicates (e.g., `flight_legs(flight_id)` is already covered by `uq_flight_legs_flight_seq(flight_id, leg_seq)`) while indexing every remaining join key and compliance predicate:

| Index Name | Table & Key Columns | Predicate (`WHERE`) | Primary Consumer Query / Rule |
| --- | --- | --- | --- |
| `ex_duty_periods_no_overlap` (GiST) | `duty_periods (crew_member_id, tstzrange(report_ts, release_ts, '[)'))` | `status IN ('ACTIVE','COMPLETED')` | `R02` real-time overlap rejection |
| `uq_duty_periods_active_crew_report` | `duty_periods (crew_member_id, report_ts)` | `status = 'ACTIVE'` | `R01`/`R02` active duty natural key |
| `uq_swap_items_replacement` | `swap_items (replacement_assignment_id)` | `replacement_assignment_id IS NOT NULL` | `R09` 0..1 replacement uniqueness |
| `idx_flight_legs_aircraft_sched` | `flight_legs (aircraft_type_id, sched_dep_ts, sched_arr_ts)` | — | Mandatory Query #1 (aircraft A, leg L window) & `R10` |
| `idx_crew_quals_active_expiry` | `crew_qualifications (expiry_date, qualification_type_id, crew_member_id)` | `status = 'ACTIVE'` | Mandatory Query #3 (30-day expiry alert) & Mandatory Query #1 |
| `idx_crew_quals_crew_type_expiry` | `crew_qualifications (crew_member_id, qualification_type_id, expiry_date)` | — | Per-crew credential history & `fn_check_assignment_eligibility()` |
| `idx_duty_periods_crew_release` | `duty_periods (crew_member_id, release_ts, report_ts)` | `status IN ('ACTIVE','COMPLETED')` | Mandatory Query #1 (`>= 12h` prior release), `fn_check_duty_rest_gap()`, `R03` |
| `idx_leg_assignments_req_pos_active` | `leg_assignments (required_position_id)` | `status = 'ACTIVE'` | Mandatory Query #2 (missing required positions count vs. `min_count`) |
| `idx_leg_assignments_duty_status` | `leg_assignments (duty_period_id, status)` | — | Duty-to-leg roster expansion & crew utilization |
| `idx_absences_crew_window` | `absences (crew_member_id, start_ts, end_ts)` | — | `R08` sick-call replacement candidates |
| `idx_swap_items_outgoing_asgn` | `swap_items (outgoing_assignment_id)` | — | `R09` swap audit trail & chained-swap traversal |
| `idx_roster_swaps_status_requested` | `roster_swaps (status, requested_ts)` | — | Pending/approved swap queues |
| `idx_bases_airport_id`, `idx_crew_members_rank_id`, `idx_crew_members_home_base_id`, `idx_rank_pos_elig_position_id`, `idx_qual_types_aircraft_type_id`, `idx_flight_legs_dep_airport`, `idx_flight_legs_arr_airport`, `idx_required_positions_crew_position_id` | FK join columns | Partial `IS NOT NULL` on nullable `aircraft_type_id` | Eliminates sequential scans during parent delete `RESTRICT` checks and multi-table joins |

---

## 3. Surprise Change Request Impact Playbook (Dec 19 Defense)

Visual reference: [Schema Change Impact Map](diagrams/schema_change_impact_map.svg) ([Mermaid source](diagrams/src/schema_change_impact_map.mmd)).

During the live oral defense on **December 19, 2026**, evaluators will inject an unannounced schema modification. Below are the exact structural propagation paths, live PostgreSQL `ALTER`/`CREATE` statements, and downstream query impacts for all core surprise scenarios.

### CR-1 (Scenario A) — Adding Reserve / Standby Duty Shifts (Schedule Page 10, Q4)

- **Business Change:** Airlines roster crews on Airport Standby (`ASB`) or Home Reserve (`RES`) shifts that count partially or fully toward cumulative duty hours (`R03`), require 12h prior rest (`R02`), block overlapping flight duties, and can be converted into active flight legs on callout.
- **Affected Tables:** `duty_periods` (primary), plus lookup `duty_types` (`duty_type_id` PK + `duty_type_code` UK) for policy-driven credit weights.
- **Zero-Breakage 3NF DDL Adaptation (Safe on Populated DB):**
  ```sql
  CREATE TABLE duty_types (
      duty_type_id           INTEGER      GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
      duty_type_code         VARCHAR(16)  NOT NULL UNIQUE,
      duty_type_name         VARCHAR(64)  NOT NULL,
      credit_factor          NUMERIC(4,2) NOT NULL DEFAULT 1.00 CHECK (credit_factor >= 0 AND credit_factor <= 1.00),
      allows_leg_assign      BOOLEAN      NOT NULL DEFAULT TRUE,
      requires_standby_base  BOOLEAN      NOT NULL DEFAULT FALSE
  );

  -- Seed baseline duty types BEFORE adding the FK on populated duty_periods
  INSERT INTO duty_types (duty_type_id, duty_type_code, duty_type_name, credit_factor, allows_leg_assign, requires_standby_base) VALUES
      (1, 'FLIGHT',          'Flight Duty',     1.00, TRUE,  FALSE),
      (2, 'AIRPORT_STANDBY', 'Airport Standby', 1.00, FALSE, TRUE),
      (3, 'HOME_RESERVE',    'Home Reserve',    0.50, FALSE, TRUE);

  -- Synchronize identity sequence after explicit seed IDs so future auto-ID inserts never collide
  SELECT setval(pg_get_serial_sequence('duty_types', 'duty_type_id'), (SELECT MAX(duty_type_id) FROM duty_types));

  ALTER TABLE duty_periods
      ADD COLUMN duty_type_id     INTEGER NOT NULL DEFAULT 1,
      ADD COLUMN standby_base_id  INTEGER NULL,
      ADD CONSTRAINT fk_duty_periods_type
          FOREIGN KEY (duty_type_id) REFERENCES duty_types (duty_type_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
      ADD CONSTRAINT fk_duty_periods_standby_base
          FOREIGN KEY (standby_base_id) REFERENCES bases (base_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT;
  -- Enforce standby_base_id requirement via BEFORE trigger referencing duty_types.requires_standby_base
  -- (avoids fragile hardcoded surrogate IDs inside a CHECK constraint when new duty_types are added).
  ```
- **Trigger & Constraint Propagation:**
  - `ex_duty_periods_no_overlap` **automatically** blocks overlapping flight and reserve duties for the same crew member with zero changes!
  - `trg_leg_assignments_duty_window` adds a 1-line check: block attaching a `leg_assignments` row unless `duty_types.allows_leg_assign = TRUE` (or convert standby duty to `'FLIGHT'` on callout).
- **Downstream Query Impact:**
  - Mandatory Query #1 (replacement candidates): can now prioritize crew already on `'AIRPORT_STANDBY'` at the leg's departure base!
  - Analytical Query (`R03` cumulative hours): multiply `(release_ts - report_ts)` by `duty_types.credit_factor`.

---

### CR-2 (Scenario B) — Aircraft Sub-Type Cross-Qualifications / Common Type Ratings (Schedule Page 10)

- **Business Change:** A pilot rated on `B737-800` may legally fly `B737-900ER` (common family type rating) or `B737-MAX8` only if holding an additional differences-training endorsement (`DIFF_TRAINING`).
- **Affected Tables:** `aircraft_types`, `qualification_types`, and new associative table `aircraft_type_cross_qualifications`.
- **Zero-Breakage 3NF DDL Adaptation:**
  ```sql
  CREATE TABLE aircraft_type_cross_qualifications (
      source_aircraft_type_id  INTEGER NOT NULL,
      target_aircraft_type_id  INTEGER NOT NULL,
      requires_diff_qual_id    INTEGER NULL,

      CONSTRAINT pk_aircraft_cross_quals
          PRIMARY KEY (source_aircraft_type_id, target_aircraft_type_id),
      CONSTRAINT fk_ac_cross_source
          FOREIGN KEY (source_aircraft_type_id) REFERENCES aircraft_types (aircraft_type_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
      CONSTRAINT fk_ac_cross_target
          FOREIGN KEY (target_aircraft_type_id) REFERENCES aircraft_types (aircraft_type_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
      CONSTRAINT fk_ac_cross_diff_qual
          FOREIGN KEY (requires_diff_qual_id) REFERENCES qualification_types (qualification_type_id)
          ON UPDATE RESTRICT ON DELETE RESTRICT,
      CONSTRAINT ck_ac_cross_distinct
          CHECK (source_aircraft_type_id <> target_aircraft_type_id)
  );
  ```
- **Trigger & Function Propagation:**
  - Update `fn_check_assignment_eligibility()` (`R04_TYPE_RATING`) and `trg_flight_legs_schedule_change_flag` so a leg's `aircraft_type_id` matches either directly (`qt.aircraft_type_id = fl.aircraft_type_id`) OR via `aircraft_type_cross_qualifications` (verifying `requires_diff_qual_id` if non-null).
- **Downstream Query Impact:**
  - Mandatory Query #1 (qualified crew for aircraft A): replace direct `qt.aircraft_type_id = leg.aircraft_type_id` join with a `LEFT JOIN aircraft_type_cross_qualifications` union match.
  - Mandatory Query #3 (30-day expiry alert): include expiring differences-training certificates linked to upcoming cross-qualified legs.

---

### CR-3 (Scenario C) — International / Long-Haul Crew Rest Differentials (Schedule Page 10, Q2)

- **Business Change:** Domestic/short-haul duties keep the 12-hour baseline rest, while international legs (`dep_airport.country_code <> arr_airport.country_code`) or long duties (`> 10h` duty length or `>= 4` timezone-hour crossings using the existing `airports.timezone_name`) mandate extended rest (e.g., 14h, 18h, or 24h) before the next duty.
- **Affected Tables:** `airports` (add `country_code`; `timezone_name` already exists), plus new policy table `rest_policies` (`is_international` is derived from departure vs. arrival `country_code` without duplicating derived flags on `flight_legs`).
- **Zero-Breakage 3NF DDL Adaptation:**
  ```sql
  ALTER TABLE airports
      ADD COLUMN country_code CHAR(2) NOT NULL DEFAULT 'EG'
          CHECK (country_code ~ '^[A-Z]{2}$');

  CREATE TABLE rest_policies (
      rest_policy_id      INTEGER      GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
      policy_code         VARCHAR(24)  NOT NULL UNIQUE,
      is_international    BOOLEAN      NOT NULL,
      min_duty_hours      NUMERIC(5,2) NOT NULL CHECK (min_duty_hours >= 0),
      max_duty_hours      NUMERIC(5,2) NULL     CHECK (max_duty_hours IS NULL OR max_duty_hours > min_duty_hours),
      required_rest_hours NUMERIC(5,2) NOT NULL CHECK (required_rest_hours >= 12.00)
  );
  ```
- **Function & Query Propagation:**
  - `fn_check_duty_rest_gap()` computes whether the preceding duty contained any leg with `dep_airport.country_code <> arr_airport.country_code` plus prior duty duration `(release_ts - report_ts)`, then looks up `required_rest_hours` from `rest_policies` instead of using a static `12.0` constant!
  - Mandatory Query #1 replaces hardcoded `INTERVAL '12 hours'` with the policy-derived required rest threshold per crew member's previous duty.

---

### CR-4 (Scenario D) — Route-Specific Cabin Language Coverage Matrix (Q11 — Promoting Saeed's Deferred `LANG_REQ`)

- **Business Change:** Client confirms Q11: international routes require a minimum number of speakers at a minimum ICAO/CEFR level across the assigned cabin crew (e.g., CAI–CDG requires ≥ 2 French speakers at Level ≥ 4).
- **Affected Tables:** New table `leg_language_requirements` referencing `flight_legs` and `qualification_types` (restricted to `qual_category = 'LANGUAGE'`).
- **DDL Adaptation:**
  ```sql
  CREATE TABLE leg_language_requirements (
      leg_language_requirement_id INTEGER  GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
      flight_leg_id               INTEGER  NOT NULL REFERENCES flight_legs (flight_leg_id) ON UPDATE RESTRICT ON DELETE CASCADE,
      qualification_type_id       INTEGER  NOT NULL REFERENCES qualification_types (qualification_type_id) ON UPDATE RESTRICT ON DELETE RESTRICT,
      min_speakers                SMALLINT NOT NULL CHECK (min_speakers > 0),
      min_proficiency_level       SMALLINT NOT NULL CHECK (min_proficiency_level BETWEEN 1 AND 6),
      CONSTRAINT uq_leg_lang_req UNIQUE (flight_leg_id, qualification_type_id)
  );
  ```
- **Query Impact:** Because `crew_qualifications.proficiency_level` is **already built into `01_schema.sql`**, zero changes are needed to `crew_qualifications`! Only a new compliance check comparing active crew `proficiency_level >= min_proficiency_level` against `min_speakers` is added.

---

### CR-5 (Scenario E) — Multi-Day Trip / Pairing Home-Base Enforcement (Q5–Q6, `R07`)

- **Business Change:** Client confirms Q5: crew do not have to return to `home_base_id` on every single duty; instead, multi-day trips (pairings) must depart from and return to `home_base_id`.
- **Affected Tables:** New parent table `pairings(pairing_id PK, crew_member_id FK, start_ts, end_ts)` (deriving home base via `crew_members.home_base_id` to preserve strict 3NF; add `base_at_assignment_id` only if historical crew base transfers must be frozen per pairing) + nullable `pairing_id FK` on `duty_periods`.
- **Query Impact:** `R07` home-base compliance query checks first leg departure airport and last leg arrival airport per `pairing_id` rather than per `duty_period_id`.

---

## 4. Engineering Issues Resolved During Logical & DDL Design (Handoff to Problems Faced Log)

These 4 authentic engineering roadblocks encountered during Days 8–10 are pre-documented for Mostafa's master `problems_faced_log.md`:

1. **Conceptual-to-Logical M:N Discrepancy (`ranks` ↔ `crew_positions`):**
   - *What went wrong:* Requirements prose and `cardinality_sentence_map.svg` defined rank-to-position eligibility as M:N, while the conceptual Crow's Foot diagram connected them as `1 : 0..*` without an FK or junction table.
   - *Fix:* Introduced `rank_position_eligibilities(rank_id, crew_position_id)` with a composite primary key, restoring strict 3NF and powering `R05` eligibility validation.
2. **PostgreSQL Limitation on Cross-Table Partial Unique Indexes (`R05`):**
   - *What went wrong:* Both requirements and conceptual docs proposed a partial unique index across `leg_assignments` joined to `required_positions` and `duty_periods` to prevent double-booking one crew member on one leg. PostgreSQL forbids joins/subqueries inside `CREATE UNIQUE INDEX`.
   - *Fix:* Rejected denormalizing `crew_member_id`/`flight_leg_id` onto `leg_assignments` (which would violate 3NF) and implemented `BEFORE INSERT OR UPDATE` trigger `trg_leg_assignments_unique_active_crew_leg` raising standard `SQLSTATE 23505`.
3. **Hard Rejection vs. Compliance Auditability on `< 12h` Rest & Expired Credentials (`R02`, `R04`, `R10`):**
   - *What went wrong:* Implementing `< 12h` rest or credential expiry as hard `BEFORE INSERT` exceptions would block real-world flight-delay ingestion and make Ahmed's boundary seed cases and Youssef Eid's violation queries impossible to test.
   - *Fix:* Separated physical impossibility (GiST `EXCLUDE` for overlapping duties, `CHECK (expiry_date > issue_date)`) from operational policy checks (`fn_check_duty_rest_gap`, `fn_check_assignment_eligibility`, and `AFTER UPDATE` auto-flagging triggers).
4. **Chicken-and-Egg Seeding Conflict on Approved Swap Items (`R09`):**
   - *What went wrong:* Requiring every `'APPROVED'` `roster_swaps` row to have `>= 1` `swap_items` row inside an `AFTER INSERT` trigger fails during SQL seeding because parent `roster_swaps` must be inserted before child `swap_items`.
   - *Fix:* Split enforcement into `trg_roster_swaps_approval_check` (`BEFORE UPDATE OF status OR DELETE` for live `PENDING → APPROVED` transitions and protecting approved headers) and `trg_swap_items_integrity` (`BEFORE INSERT OR UPDATE OR DELETE` validating non-null replacement, matching `required_position_id`, single approved outgoing swap, and immutability of approved items).

# Legal to Fly — Defense Readiness Pack

**Prepared by** Mostafa Makkawy Mohamed (931250616)  
**Role** Problems Log, Documentation Integration & Defense Readiness Lead  
**Dates** 18–19 December 2026

This pack collects the materials for the final submission and oral defense on **19 December 2026**: the Surprise Change Request impact matrix, the dry-run oral Q&A for all six members, and the presentation walkthrough.

Related diagrams:

- [End-to-End Database Build & Verification Pipeline](diagrams/build_verification_pipeline.svg) ([Mermaid source](diagrams/src/build_verification_pipeline.mmd))
- [Surprise Business Rule Impact Matrix](diagrams/surprise_business_rule_impact_matrix.svg) ([Mermaid source](diagrams/src/surprise_business_rule_impact_matrix.mmd))
- [Executive Presentation & Defense Walkthrough Map](diagrams/defense_walkthrough_map.svg) ([Mermaid source](diagrams/src/defense_walkthrough_map.mmd))

---

## 1. Surprise Change Request Impact Matrix

The detailed DDL playbooks are in [physical_ddl_and_defense_guide.md](physical_ddl_and_defense_guide.md) §3.

| CR | Likely prompt (client question) | Affected tables | Live DDL action | Trigger / function impact | Query impact | Risk |
| --- | --- | --- | --- | --- | --- | --- |
| **CR-1** | Q4: Airport Standby / Home Reserve shifts count toward duty hours and block overlap | `duty_periods` (alter) · `duty_types` (new) | Create `duty_types` with `credit_factor`, `allows_leg_assign`, `requires_standby_base`; seed 3 rows + `setval` sequence sync; `ALTER duty_periods ADD duty_type_id DEFAULT 1` + `standby_base_id NULL`; enforce standby base via trigger | GiST `EXCLUDE` unchanged (already blocks overlap); add `allows_leg_assign` check in `trg_leg_assignments_duty_window` | MQ1 can prefer standby crew at departure base; EQ4 multiplies duty hours by `credit_factor` | **High** |
| **CR-2** | Type-rating family: a rating on one aircraft sub-type covers a family member, with differences training for some variants | `aircraft_types`, `qualification_types` unchanged · `aircraft_type_cross_qualifications` (new) | New associative table `(source_aircraft_type_id, target_aircraft_type_id)` CPK, FK `requires_diff_qual_id`, CHECK `source <> target` | `fn_check_assignment_eligibility` (R04) and the R10 aircraft-swap trigger accept a direct rating OR a cross-qualification | MQ1 adds cross-qualification match; MQ3 adds expiring differences-training certificates | **High** |
| **CR-3** | Q2: International or long duties need more than 12h rest (14h / 18h / 24h) | `airports` (alter: `country_code`) · `rest_policies` (new) | `ALTER airports ADD country_code CHAR(2) DEFAULT 'EG'` + CHECK regex; create `rest_policies` with `required_rest_hours >= 12` | `fn_check_duty_rest_gap` reads the required rest from policy instead of the constant 12.0; GiST unchanged | MQ1 replaces `INTERVAL '12 hours'` with the policy threshold; EQ7 tags long-haul duties | **Medium** |
| **CR-4** | Q11: A route needs at least N cabin crew who speak a language at level >= L | `crew_qualifications` (already has `proficiency_level`) · `leg_language_requirements` (new) | New table: `flight_leg_id` FK CASCADE, `qualification_type_id` FK (LANGUAGE category), `min_speakers > 0`, `min_proficiency_level 1..6`, UNIQUE (leg, qualification) | No existing trigger changes; optional team-coverage check before leg publication | New compliance check counts ACTIVE cabin crew with `proficiency_level >= min`; MQ1 / MQ2 unchanged | **Low** |
| **CR-5** | Q5–Q6: Home-base departure and return apply to a multi-day pairing, not each duty | `pairings` (new) · `duty_periods` (alter: `pairing_id NULL`) | Create `pairings(pairing_id PK, crew_member_id FK, start_ts, end_ts)` (home base derived via `crew_members.home_base_id` to preserve 3NF); `ALTER duty_periods ADD pairing_id INTEGER NULL` + FK | GiST, R05, R06, R08 triggers unchanged; R07 moves to the query layer | EQ7 compares first departure and last arrival per `pairing_id`; NULL pairings keep the single-duty rule | **Medium** |

### 4-step live answer for any surprise change

1. Name the affected rule (`R01`–`R10`) and the affected tables.
2. Pick the safe DDL pattern: new lookup or associative table, nullable FK or `DEFAULT` first, `CHECK` last.
3. Name the trigger, function or query that must change.
4. Run the DDL on the populated database, re-run the 9 queries, and show zero errors. Never drop a column during the exam.

---

## 2. Dry-Run Oral Defense Q&A (All 6 Members)

### Mostafa Makkawy Mohamed — 931250616 — Problems Log, Documentation & Defense Lead

1. **Q: Which problems did the team hit, and what was the lesson from the most serious one?**  
   A: The log has 7 entries P1–P7. The most serious was P3, mixing physical impossibility with policy violation. Overlapping duties cannot exist, so `ex_duty_periods_no_overlap` hard-blocks them. A delayed flight can leave 11h 59m of rest; that is a real fact that must be stored, flagged and reported, so it is checked by `fn_check_duty_rest_gap()` and the queries. The lesson: record, flag, report.
2. **Q: How do you know the whole database still works from scratch?**  
   A: I ran the full pipeline on an empty database: schema, seed, queries, DDL suite T01–T24, edge-case suite. All checks passed, and query row counts match `outputs/query_results.txt` exactly: 3, 15, 3, 2, 2, 6, 63, 9, 1. See `outputs/e2e_reproduction_log.txt`.
3. **Q: You changed two test files and the seed. Did you weaken any test?**  
   A: No. I fixed T24a to catch `restrict_violation` (23001) which is the real SQLSTATE of `ON DELETE RESTRICT`. I rewrote `edge_case_tests.sql` for the 17-table schema because it still used the old `crew_rostering` table names. The assertions stayed strict: every illegal insert must be rejected.
4. **Q: Where is the Surprise Change playbook, and who answers what?**  
   A: `physical_ddl_and_defense_guide.md` §3 holds the full DDL playbooks CR-1..CR-5 and `surprise_business_rule_impact_matrix.svg` is the one-page matrix. Shehab owns the DDL part, Saeed owns the normalization effect, Youssef Eid owns query impact, Ahmed owns data impact, Youssef Mohamed owns the rule scope, and I keep the team on the 4-step answer.
5. **Q: Prove the database is local and self-contained (zero hostage policy).**  
   A: The Zip folder contains all four deliverables. `bash tests/run_full_pipeline.sh` re-runs everything with one command on PostgreSQL 15+.

### Youssef Mohamed Ahmed Mahmoud — 931230373 — Requirements & Business Rules Lead

1. **Q: Why did you ask 12 client questions?**  
   A: The rules depend on client policy: rest window (Q1–Q2), cumulative cap (Q3–Q4), standby credit (Q4), home-base scope (Q5–Q6), swap and sick-call handling (Q6–Q7), credential cutoff (Q8–Q9), staffing and language rules (Q10–Q11), and change review (Q12). Each answer moves a rule across enforcement layers.
2. **Q: Give one example of a rule enforced by the database and one by a query.**  
   A: R01 date order and R02 overlap are hard DDL rules (`CHECK`, GiST `EXCLUDE`). R03 monthly cumulative hours is a query rule (EQ4) because the policy cap is still an assumption (100h) and the report is needed even when violated.
3. **Q: Why separate `required_positions` from `leg_assignments`?**  
   A: The requirement is a minimum headcount per position. A placement is a fact. Separating them lets a leg be understaffed (MQ2), lets `min_count` be 2 or more, and keeps vacancies visible.
4. **Q: Why not fixed CPT and FO columns on each leg?**  
   A: Position types and counts vary by leg. Fixed columns repeat groups, break 1NF, and cannot express `min_count > 1` or variable ranks.
5. **Q: What is still an assumption?**  
   A: The 100h monthly cap (EQ4), multi-day pairing scope (R07, EQ7), language coverage (Q11, CR-4) and standby credit (Q4, CR-1). Each one has a playbook in the surprise change section.

### Saeed Nadeem Saeed Shaarawy — 931230139 — Conceptual E-R & Normalization Lead

1. **Q: Show the M:N relationship and how you resolved it.**  
   A: `ranks` ↔ `crew_positions`: each rank may qualify for zero or more positions, and each position may accept zero or more ranks. I resolved it with `rank_position_eligibilities(rank_id, crew_position_id)` with a composite primary key, no non-key attributes, so it is in 3NF.
2. **Q: Which transitive dependencies did you remove in Form A?**  
   A: `rank_code → rank_name`, `home_base → base_airport`, `aircraft_type → family`, and `qual_code → qual_name, aircraft_type`. Each moved into its own relation: `ranks`, `bases`/`airports`, `aircraft_types`, `qualification_types`.
3. **Q: Why is `duty_periods` a weak entity?**  
   A: It has no identity without its owner `crew_members`. The partial key is `report_ts`; the natural key is (`crew_member_id`, `report_ts`), enforced as a partial unique index over `status = 'ACTIVE'`. It keeps a surrogate `duty_period_id` because many tables reference it.
4. **Q: Why is `leg_assignments` an associative entity?**  
   A: It resolves the ternary ASSIGNS relationship between crew member, leg position and duty period. It also stores `assignment_version`, so swap history v1 → v2 → v3 survives without overwriting rows.
5. **Q: How do you know the decomposition is lossless?**  
   A: Each decomposition follows `X → A` where `X` becomes a candidate key of a new relation. Joining back on these keys on `ROSTER_1NF` gives the same rows with no spurious tuples. Section A.5 of `normalization.md` shows the join path.

### Shehab Hossam El-Din Helmy Mohamed — 931230153 — Logical Schema & Physical DDL Lead

1. **Q: Why a trigger for R05 and not a partial unique index?**  
   A: PostgreSQL cannot create a unique index across `leg_assignments`, `duty_periods` and `required_positions`. Copying `crew_member_id` and `flight_leg_id` onto `leg_assignments` would denormalize the schema. `trg_leg_assignments_unique_active_crew_leg` resolves both keys and raises standard `23505`.
2. **Q: Why is `ON DELETE RESTRICT` used on most FKs and `CASCADE` on a few?**  
   A: Regulatory history (credentials, duties, assignments, absences, swaps) must never delete silently, so it uses `RESTRICT`. Pure compositions (`flight_legs`, `required_positions`, `swap_items` of a draft swap, junction rows) use `CASCADE`, and PostgreSQL still blocks the cascade if a restricted child exists. T24 proves both.
3. **Q: How does the GiST exclusion work?**  
   A: `EXCLUDE USING GIST (crew_member_id WITH =, tstzrange(report_ts, release_ts, '[)') WITH &&) WHERE status IN ('ACTIVE','COMPLETED')`. Half-open ranges allow one duty to end exactly when the next begins. `CANCELLED` duties stay for audit and do not block. Test T09 and T10 prove both cases.
4. **Q: Why split enforcement into four layers?**  
   A: Hard constraints block impossible facts. Guard triggers protect cross-table invariants. Transactional validators check eligibility before confirmation. `AFTER` triggers save the operational change and flag affected ACTIVE assignments. Queries produce the exception reports. This keeps 3NF and still catches every rule.
5. **Q: A live `ALTER` on a populated table must not break existing rows. How do you do it?**  
   A: Add the new table first, seed any lookup rows, add the column with a `DEFAULT` or `NULL`, then add the FK and CHECK. The CR-1 playbook shows the exact order: `duty_types` rows before `fk_duty_periods_type`.

### Ahmed Sabry Hamza Heikal — 931230030 — Test Data Curation & Edge-Case Seeding Lead

1. **Q: How did you keep the seed compatible with FK order?**  
   A: I followed the five-tier dependency order in `logical_relational_schema.md` §6.1: lookup tables first, then bases/flights/legs, then crew and required positions, then credentials/duties/absences, then assignments and swap items. Absences are inserted after assignments so the R08 trigger flags assignment 27 live.
2. **Q: Which boundary cases did you engineer?**  
   A: Crew 7 with 2.50h rest before Leg 3 (excluded by MQ1), three credentials expiring within 30 days with assignments past expiry (MQ3), 15 understaffed rows with 17 open slots (MQ2), chained approved swaps v1→v2→v3 (EQ6), sick call ABS-2026-001 that auto-flags assignment 27 (EQ5/EQ9), crews 18 and 19 over the 100h cap (EQ4), and home-base mismatches for crews 4, 10, 13, 14, 16 (EQ7).
3. **Q: Why does the seed use explicit IDs and `TRUNCATE ... RESTART IDENTITY`?**  
   A: Results must be deterministic. Explicit IDs make the edge cases reproducible across runs, and `TRUNCATE ... RESTART IDENTITY CASCADE` makes the script idempotent. I verified that a second run gives the same row counts.
4. **Q: Why is there no unintended `< 12h` gap between duties in the seed?**  
   A: Rest below 12h is allowed in `duty_periods` by design, because a delay can create it; it is checked by `fn_check_duty_rest_gap()` and the queries. To keep MQ1's exclusions clean, the seed keeps every gap between consecutive duties ≥ 12h. The only 2.50h case is the gap between crew 7's last release (07:30 UTC) and Leg 3 departure (10:00 UTC).
5. **Q: What does the new `edge_case_tests.sql` verify that the DDL suite does not?**  
   A: The DDL suite checks constraints and triggers with isolated fixtures. The edge-case suite checks the seeded dataset itself: the 17-table row counts, the FLAGGED sick call, the three expiring qualifications, crew 7's rest, the chained swaps and the 15/17 shortage totals. Both run inside rolled-back transactions.

### Youssef Eid Helal — 931250648 — SQL Query Engineering & Compliance Validation Lead

1. **Q: Explain MQ1 and why crew 7 is excluded.**  
   A: MQ1 finds open slots on Leg 3 (B77W, LHR→JFK) and checks rank eligibility, active crew, active type rating, medical, absences and ≥ 12h rest from the last release. Crew 7 has the B77W rating, but only 2.50h rest after release at 07:30 UTC. Crews 6 and 8 are valid FO candidates and crew 15 is a valid FA candidate: 3 rows.
2. **Q: Why does MQ2 show Leg 6 FA as understaffed when an assignment exists?**  
   A: Assignment 27 is `FLAGGED` after the sick call, not `ACTIVE`. Only `ACTIVE` rows count as filled seats, so the seat is open. That is the R08 rule: flagged work does not staff a leg.
3. **Q: Why is MQ3 limited to `2026-12-12 < expiry_date <= 2027-01-11`?**  
   A: The anchor is the roster freeze date 2026-12-12. The alert is forward-looking: it catches credentials that expire in the next 30 days while the crew member is assigned after expiry. Credentials already expired before the anchor are outside the window. Live assignment states are `ACTIVE`, `FLAGGED` and `COMPLETED`; `SUPERSEDED` and `CANCELLED` do not count.
4. **Q: How does EQ6 audit a chained swap without losing versions?**  
   A: A recursive CTE starts at assignments that were never a replacement (v1), then follows `outgoing_assignment_id → replacement_assignment_id` to v2 and v3. Approved swaps are immutable by trigger, so the chain is stable. The seeded chain SW-2026-001 → SW-2026-002 shows v1 and v2 `SUPERSEDED` and v3 `ACTIVE`.
5. **Q: One query makes an assumption visible. Which one?**  
   A: EQ4 uses a 100h monthly duty cap, and EQ7 measures home base per duty. Both are marked in the query catalogue as pending Q3 and Q5. The cap literal sits in the `params` CTE so it can change in one line, and CR-5 gives the pairing rewrite for EQ7.

---

## 3. Walkthrough Timeline (≈ 33 minutes)

Follow `defense_walkthrough_map.svg`. Part 1 (steps 1–4) ≈ 13 min: problem, conceptual/normalization, logical schema, physical DDL. Part 2 (steps 5–7) ≈ 10 min: seed, queries, problems log and end-to-end evidence. Part 3 (step 8) ≈ 10 min: surprise change and oral Q&A. Keep the local repository open for any live re-run: `01_schema.sql` → `02_seed_data.sql` → `03_queries.sql` → `tests/`.

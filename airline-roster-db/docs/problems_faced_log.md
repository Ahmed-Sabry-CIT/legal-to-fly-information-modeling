# Legal to Fly — Problems Faced Log

**Prepared by** Mostafa Makkawy Mohamed  
**Student ID** 931250616  
**Role** Problems Log, Documentation Integration & Defense Readiness Lead  
**Dates** 15–19 December 2026

This log records genuine technical and modeling problems found across the project. Each entry states what went wrong, the root cause, the fix, and the lesson learned. The entries come from the module documents (`requirements_analysis.md`, `conceptual_er_model.md`, `normalization.md`, `logical_relational_schema.md`, `physical_ddl_and_defense_guide.md`, `sql_queries_and_validation.md`) and from the end-to-end reproduction run on 19 December 2026 ([`outputs/e2e_reproduction_log.txt`](../outputs/e2e_reproduction_log.txt)).

| # | Area | Problem in one line | Status |
| --- | --- | --- | --- |
| P1 | Conceptual / logical modeling | Rank-to-position eligibility was modeled as `1 : 0..*`, but the rules define M:N | Resolved |
| P2 | Physical DDL (`R05`) | PostgreSQL cannot build a cross-table partial unique index | Resolved |
| P3 | Enforcement design (`R02`, `R04`, `R10`) | Hard rejection of `< 12h` rest and expired credentials blocked audit and testing | Resolved |
| P4 | Triggers / seeding (`R09`) | Approval-completeness trigger failed while seeding approved swaps | Resolved |
| P5 | Schema drift (seed and tests) | Seed script and edge-case test suite targeted the old 13-table schema | Resolved |
| P6 | Verification test (T24a) | Test caught `foreign_key_violation` for an `ON DELETE RESTRICT` error | Resolved |
| P7 | Query edge cases (MQ2, MQ3) | Counting wrong assignment states and wrong expiry window changed the results | Resolved |

---

## P1 — Rank-to-position eligibility was drawn as `1 : N` but the business rules are M:N

- **What went wrong:** The requirements and the cardinality sentence map (`cardinality_sentence_map.svg`) said *"Each rank may qualify for zero or more positions. Each position may accept zero or more ranks."* The conceptual Crow's Foot diagram, however, drew `ranks` to `crew_positions` as `1 : 0..*` with no foreign key and no junction table. The logical schema could not enforce `R05` (rank eligibility) from that drawing.
- **Root cause:** The relationship was treated as a simple lookup. A Captain (`CPT`) can fill a Captain seat or a Senior First Officer seat, a Senior First Officer can fill three positions, and a Purser can fill a Purser seat or a Senior Flight Attendant seat (rank rules, client question Q10). One rank maps to many positions and one position accepts many ranks.
- **Fix:** Added the associative table `rank_position_eligibilities(rank_id, crew_position_id)` with a composite primary key and two foreign keys (`fk_rank_pos_elig_rank`, `fk_rank_pos_elig_position`). The column counts as 16 conceptual entities plus 1 associative table = 17 physical tables. `fn_check_assignment_eligibility()` now joins this table for the `R05_RANK` check.
- **Lesson learned:** A cardinality sentence and a diagram must be reviewed together. When both directions say "zero or more", the relationship is M:N and needs a junction relation in 3NF.

## P2 — PostgreSQL cannot create the cross-table partial unique index proposed for `R05`

- **What went wrong:** The requirements and the conceptual model proposed a partial unique index on `leg_assignments` joined to `required_positions` and `duty_periods` to stop one crew member from holding two active placements on the same leg. PostgreSQL rejects joins and subqueries inside `CREATE UNIQUE INDEX`.
- **Root cause:** The uniqueness rule is a cross-table invariant. `leg_assignments` stores `duty_period_id` (which gives the crew member) and `required_position_id` (which gives the leg), not `crew_member_id` or `flight_leg_id`. PostgreSQL indexes only columns of one table.
- **Fix:** Rejected copying `crew_member_id` and `flight_leg_id` onto `leg_assignments`, because that would duplicate facts and break 3NF. Used a `BEFORE INSERT OR UPDATE` trigger, `trg_leg_assignments_unique_active_crew_leg`, that resolves the crew member and the leg through the foreign keys and raises `SQLSTATE 23505` (`unique_violation`) on a second `'ACTIVE'` placement. Verified by test T12 and by edge-case test 4.
- **Lesson learned:** A declarative constraint is preferable only when the engine can express it. A trigger that raises a standard SQLSTATE keeps the invariant while the schema stays normalized.

## P3 — Hard rejection of `< 12h` rest and expired credentials made audit and testing impossible

- **What went wrong:** The first draft enforced the 12-hour rest rule and the credential expiry rule as hard `BEFORE INSERT` exceptions. A delayed flight that leaves 11h 59m of rest would then be rejected by the database. The same design would also block the boundary seed cases (`< 12h` rest, credentials expiring within 30 days, assignments after expiry) and the violation queries `MQ1`, `MQ3`, `EQ5`.
- **Root cause:** The design mixed two different categories. One category is a physical impossibility: one person cannot work two overlapping duties, and an expiry date cannot come before its issue date. The other category is an operational policy that a real airline must record, flag and report, even when it is violated.
- **Fix:** Split the rules across four enforcement layers. `EXCLUDE USING GIST` (`ex_duty_periods_no_overlap`) and `CHECK (expiry_date > issue_date)` hard-block impossible facts. The `STABLE` functions `fn_check_duty_rest_gap()` and `fn_check_assignment_eligibility()` return structured pass/fail results before confirmation. The `AFTER` triggers flag affected active assignments as `'FLAGGED'` and keep completed work. The queries produce the exception reports (MQ1–MQ3, EQ4–EQ9).
- **Lesson learned:** Separate "this fact cannot exist" from "this fact is a policy violation". Record the violation, then flag and report it. Never silently delete operational facts.

## P4 — Approval-completeness trigger on swaps failed during seeding

- **What went wrong:** An `AFTER INSERT` trigger required every `'APPROVED'` row in `roster_swaps` to have at least one `swap_items` row. During seeding, the parent `roster_swaps` row must be inserted before its child `swap_items` rows, so the trigger fired too early and aborted the seed transaction.
- **Root cause:** Referential completeness was checked at parent insert time, but the child rows cannot exist yet. A swap also moves through states (`PENDING` → `APPROVED`), and only the final state needs the completeness check.
- **Fix:** Split the enforcement. `trg_roster_swaps_approval_check` runs `BEFORE UPDATE OF status OR DELETE`, rejects `PENDING → APPROVED` when no item has a replacement, and protects approved headers. `trg_swap_items_integrity` runs `BEFORE INSERT OR UPDATE OR DELETE`, checks the non-null replacement, the matching `required_position_id`, one approved outgoing swap per item and immutability after approval. Verified by tests T14, T15, T19, T23.
- **Lesson learned:** A trigger should fire on the transition that makes a rule true, not on the first insert of the parent row.

## P5 — Seed script and edge-case tests still targeted the old 13-table schema

- **What went wrong:** After Gate 2 locked the 17-table schema in `01_schema.sql`, the seed script still referenced the superseded 13-table `crew_rostering` schema. During the 19 December end-to-end run, `tests/edge_case_tests.sql` still had `SET search_path TO crew_rostering`, old table names (`airport`, `assignment`, `crew_swap`, `flight_leg`) and old rows (`fl.leg_id`, `fl.scheduled_dep_utc`) that do not exist in the locked schema.
- **Root cause:** Parallel module work changed the logical schema after the seed and the early edge-case tests were written. Each module passed its own review, but no single run executed all files in sequence against a fresh database.
- **Fix:** Reconciled `02_seed_data.sql` to the 17-table schema (documented in `sql_queries_and_validation.md` §2) and rewrote `tests/edge_case_tests.sql` against the same schema: row counts across all 17 seeded tables, negative tests for the GiST exclusion, date `CHECK`, `R05` duplicate placement and `R06` duty window, plus boundary queries for the auto-flagged sick call, the three expiring qualifications, crew 7's 2.50h rest before Leg 3, the chained approved swaps and the 15 understaffed rows / 17 open slots. Added `tests/run_full_pipeline.sh` to run schema, seed, queries and both test suites in one sequence. Verified in `outputs/e2e_reproduction_log.txt`.
- **Lesson learned:** A database change is not done until the whole pipeline (DDL → seed → queries → tests) runs from scratch on an empty database. Run the full pipeline after every schema change.

## P6 — Verification test caught the wrong SQLSTATE for `ON DELETE RESTRICT`

- **What went wrong:** Test T24a in `tests/ddl_verification_tests.sql` tried to delete a crew member with dependent rows and expected a foreign key violation. The test failed on the first end-to-end run. The raised error was `restrict_violation` (`SQLSTATE 23001`), not `foreign_key_violation` (`SQLSTATE 23503`).
- **Root cause:** In PostgreSQL, `ON DELETE RESTRICT` raises `23001 (restrict_violation)`. `23503 (foreign_key_violation)` is raised by `NO ACTION` checks and by missing-key violations. The test used the wrong exception condition name.
- **Fix:** Changed the handler in T24a to `EXCEPTION WHEN restrict_violation THEN NULL` and left the test assertion unchanged: the delete must be rejected, and the later `CASCADE` check for an unstaffed draft flight must still pass. Re-ran the suite: all assertions T01–T24 passed in a rolled-back transaction and the seeded row counts stayed identical.
- **Lesson learned:** Catch the exact SQLSTATE that the rule produces. A test that fails for an unexpected reason can hide a real defect.

## P7 — Query edge cases changed the result counts for MQ2 and MQ3

- **What went wrong:** Two query rules gave wrong counts in early versions. First, MQ2 counted every `leg_assignments` row as a filled seat, so a `FLAGGED` or `SUPERSEDED` placement hid a real vacancy: Leg 6 FA was staffed by a `FLAGGED` assignment (id 27) and still showed as filled. Second, MQ3 reported credentials that had already expired before the audit anchor `2026-12-12`, which is outside the forward-looking 30-day alert window, and it counted `SUPERSEDED` or `CANCELLED` placements as active assignments.
- **Root cause:** The queries did not define the row states that count as real. "Required headcount" and "filled seat" are different facts when versions and disruptions exist. "Expires within 30 days" is a range `as_of_date < expiry_date <= as_of_date + 30 days`, not "expiry_date <= as_of_date + 30 days".
- **Fix:** MQ2 counts only `la.status = 'ACTIVE'` placements with `COUNT(...) FILTER (WHERE la.status = 'ACTIVE')`, so `FLAGGED`, `SUPERSEDED` and `CANCELLED` rows never fill a seat, and it excludes legs with status `CANCELLED` or `COMPLETED`. MQ3 uses the open-closed window `(2026-12-12, 2027-01-11]`, keeps only live assignments (`ACTIVE`, `FLAGGED`, `COMPLETED`) and keeps the inactive-crew violation visible on purpose. The corrected counts are MQ2 = 15 rows / 17 open slots and MQ3 = 3 rows; both were re-verified in the 19 December run.
- **Lesson learned:** Define the state filter before writing the aggregate. Versioned and auto-flagged rows must never count as active coverage.

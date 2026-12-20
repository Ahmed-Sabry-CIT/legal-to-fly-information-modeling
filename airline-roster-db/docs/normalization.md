# Legal to Fly — Normalization Proof: UNF to 3NF

**Prepared by** Saeed Nadeem Saeed Shaarawy
**Student ID** 931230139
**Dates** 8–9 December 2026

This document normalizes two raw operational forms step by step: the **Monthly Crew Roster Sheet**
and the **Flight Leg Qualification Matrix**. Each step states the rule that is broken, the operation
that fixes it, and the relations that result. The final relations match the conceptual model in
[conceptual_er_model.md](conceptual_er_model.md).

Notation: `A → B` means A functionally determines B. `PK` is the primary key. `FK` is a foreign key.
Intervals are half-open `[start, end)`.

---

## Form A — Monthly Crew Roster Sheet

### A.1 Unnormalized form (UNF)

One row per crew member per month. The row holds the crew facts, a repeating group of flight legs,
and a repeating group of qualifications inside a single cell.

| roster_month | crew_no | crew_name | rank_code | rank_name | home_base | base_airport | medical_expiry | leg_1 | leg_2 | leg_3 | qualifications |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 2026-12 | 1001 | Nadia Farouk | CPT | Captain | CAI | HECA | 2027-04-30 | MS301/1 02 Dec CAI-ASW B737 | MS301/2 02 Dec ASW-CAI B737 | MS410/1 03 Dec CAI-HBE A320 | B737:2030-01-31, MED:2027-04-30, ENG:5 |
| 2026-12 | 1002 | Omar Selim | FO | First Officer | CAI | HECA | 2026-12-20 | MS301/1 02 Dec CAI-ASW B737 | — | — | B737:2026-12-11, MED:2026-12-20 |
| 2026-12 | 1003 | Hala Nabil | FA | Flight Attendant | HRG | HEGN | 2027-09-15 | MS301/1 02 Dec CAI-ASW B737 | MS301/2 02 Dec ASW-CAI B737 | — | A320:2028-06-30, MED:2027-09-15, FRA:4 |

Problems:

- `leg_1 … leg_3` are repeating groups. The number of legs is not fixed.
- The `qualifications` cell holds several values. The cell is not atomic.
- The cell mixes three different facts: a rating, a medical certificate and a language level.
- No key can identify one placement. The row is identified by crew and month only.

### A.2 First normal form (1NF)

Rules applied: atomic values in every cell, no repeating groups, one key per relation.

The repeating leg group becomes one row per leg. The qualification cell splits into one row per
credential. Roster facts and credential facts must not share a relation, so the form becomes two
relations.

**`ROSTER_1NF`** — PK (`crew_no`, `flight_no`, `leg_seq`, `leg_date`)

| crew_no | roster_month | crew_name | rank_code | rank_name | home_base | base_airport | flight_no | leg_seq | leg_date | dep_airport | arr_airport | aircraft_type | position_code | report_ts | release_ts |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1001 | 2026-12 | Nadia Farouk | CPT | Captain | CAI | HECA | MS301 | 1 | 2026-12-02 | CAI | ASW | B737 | CPT | 2026-12-02 06:00 | 2026-12-02 12:30 |
| 1001 | 2026-12 | Nadia Farouk | CPT | Captain | CAI | HECA | MS301 | 2 | 2026-12-02 | ASW | CAI | B737 | CPT | 2026-12-02 06:00 | 2026-12-02 12:30 |
| 1001 | 2026-12 | Nadia Farouk | CPT | Captain | CAI | HECA | MS410 | 1 | 2026-12-03 | CAI | HBE | A320 | CPT | 2026-12-03 05:30 | 2026-12-03 10:10 |
| 1002 | 2026-12 | Omar Selim | FO | First Officer | CAI | HECA | MS301 | 1 | 2026-12-02 | CAI | ASW | B737 | FO | 2026-12-02 06:00 | 2026-12-02 12:30 |
| 1003 | 2026-12 | Hala Nabil | FA | Flight Attendant | HRG | HEGN | MS301 | 1 | 2026-12-02 | CAI | ASW | B737 | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |
| 1003 | 2026-12 | Hala Nabil | FA | Flight Attendant | HRG | HEGN | MS301 | 2 | 2026-12-02 | ASW | CAI | B737 | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |

**`CREW_QUAL_1NF`** — PK (`crew_no`, `qual_code`)

| crew_no | crew_name | qual_code | qual_name | aircraft_type | proficiency_level | issue_date | expiry_date |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1001 | Nadia Farouk | B737 | B737 type rating | B737 | — | 2020-02-01 | 2030-01-31 |
| 1001 | Nadia Farouk | MED | Class 1 medical | — | — | 2026-05-01 | 2027-04-30 |
| 1001 | Nadia Farouk | ENG | English proficiency | — | 5 | 2022-03-14 | 2028-03-13 |
| 1002 | Omar Selim | B737 | B737 type rating | B737 | — | 2019-12-12 | 2026-12-11 |
| 1002 | Omar Selim | MED | Class 1 medical | — | — | 2026-06-21 | 2026-12-20 |
| 1003 | Hala Nabil | A320 | A320 type rating | A320 | — | 2021-07-01 | 2028-06-30 |
| 1003 | Hala Nabil | MED | Class 1 medical | — | — | 2026-09-16 | 2027-09-15 |
| 1003 | Hala Nabil | FRA | French proficiency | — | 4 | 2022-04-01 | 2028-03-31 |

The report and release times repeat on every leg row of a duty. This is not a 1NF violation, because
a value is single. It is a redundancy that 2NF and 3NF will remove.

### A.3 Second normal form (2NF)

`ROSTER_1NF` has a composite key (`crew_no`, `flight_no`, `leg_seq`, `leg_date`). Several non-key
attributes depend on part of the key only.

| Attribute depends on | Partial dependency | Verdict |
| --- | --- | --- |
| `crew_no` | crew_name, rank_code, rank_name, home_base, base_airport | 2NF violation |
| (`flight_no`, `leg_seq`, `leg_date`) | dep_airport, arr_airport, aircraft_type, roster_month | 2NF violation |
| (`crew_no`, `report_ts`) — duty grouping | report_ts, release_ts (do not depend on leg_seq/flight_no) | 2NF violation (a duty, not a leg) |
| full key | position_code | No violation |

Decomposition (using natural duty key `crew_no, report_ts` so multiple duties on one date or overnight duties remain distinct):

- `CREW(crew_no → crew_name, rank_code, rank_name, home_base, base_airport)`
- `FLIGHT_LEG(flight_no, leg_seq, leg_date → dep_airport, arr_airport, aircraft_type)`
- `DUTY(crew_no, report_ts → release_ts)`
- `ASSIGNMENT(crew_no, flight_no, leg_seq, leg_date → report_ts, position_code)`

`CREW_QUAL_1NF` has composite key (`crew_no`, `qual_code`). Two partial dependencies violate 2NF:
`crew_no → crew_name` (already in `CREW`) and `qual_code → qual_name, aircraft_type` (belongs to
a separate `QUAL_TYPE` relation). Splitting them removes all partial dependencies:

- `QUAL_TYPE(qual_code → qual_name, aircraft_type)`
- `CREW_QUAL(crew_no, qual_code → proficiency_level, issue_date, expiry_date)` *(extended in Form B with `issuer, issuance_ref` so overlapping renewals are retained)*

### A.4 Third normal form (3NF)

A relation is in 3NF when no non-key attribute determines another non-key attribute, and every
determinant is a candidate key.

| Relation | Transitive dependency | Hidden fact | Anomaly if kept |
| --- | --- | --- | --- |
| `CREW` | rank_code → rank_name | Rank name | Rename "Captain" and you must update every crew row. |
| `CREW` | home_base → base_airport | Base airport | Move a base to another airport and you must update every crew row. |
| `FLIGHT_LEG` | aircraft_type → aircraft family | Aircraft type facts | Change fleet family details and you must update every leg row. |
| `FLIGHT_LEG` | dep_airport / arr_airport → airport name | Airport catalog | Rename an airport and you must update every leg row. |
| `ASSIGNMENT` | position_code → position name | Crew position catalog | Rename a position and you must update every assignment row. |
| `DUTY` | report_ts → release_ts is not a dependency | — | No action. |

Decomposition and rename to the final tables:

| From | To | Key |
| --- | --- | --- |
| `CREW` | `crew_members` | `crew_member_id` |
| `CREW.rank_code, rank_name` | `ranks` | `rank_id` |
| `CREW.home_base, base_airport` | `bases`, `airports` | `base_id`, `airport_id` |
| `FLIGHT_LEG` | `flights`, `flight_legs`, `aircraft_types`, `airports` | `flight_id`, `flight_leg_id`, `aircraft_type_id`, `airport_id` |
| `DUTY` | `duty_periods` | `duty_period_id` |
| `ASSIGNMENT` | `required_positions`, `leg_assignments`, `crew_positions` | `required_position_id`, `leg_assignment_id`, `crew_position_id` |
| `QUAL_TYPE`, `CREW_QUAL` | `qualification_types`, `crew_qualifications` | `qualification_type_id`, `crew_qualification_id` |

Detailed final relations (13 tables derived directly from Form A + Form B, plus 3 operational disruption tables `absences`, `roster_swaps`, `swap_items` from the requirements specification and 1 associative M:N resolution table `rank_position_eligibilities` locked in Gate 2 = **17 tables in strict 3NF**):

- `ranks(rank_id PK, rank_code UNIQUE, rank_name)`
- `airports(airport_id PK, airport_code UNIQUE, airport_name)`
- `bases(base_id PK, base_code UNIQUE, airport_id FK → airports)`
- `crew_members(crew_member_id PK, employee_no UNIQUE, full_name, rank_id FK, home_base_id FK)`
- `crew_positions(crew_position_id PK, position_code UNIQUE, position_name)`
- `rank_position_eligibilities(rank_id PK/FK, crew_position_id PK/FK)` *(M:N resolution between `ranks` and `crew_positions`)*
- `aircraft_types(aircraft_type_id PK, type_code UNIQUE, family)`
- `qualification_types(qualification_type_id PK, qual_code UNIQUE, qual_name, aircraft_type_id FK NULL)`
- `crew_qualifications(crew_qualification_id PK, crew_member_id FK, qualification_type_id FK, issuer, issuance_ref, issue_date, expiry_date, proficiency_level NULL, UNIQUE(crew_member_id, qualification_type_id, issuer, issuance_ref))`
- `flights(flight_id PK, carrier_code, flight_no, operating_date, occurrence_no, UNIQUE(carrier_code, flight_no, operating_date, occurrence_no))`
- `flight_legs(flight_leg_id PK, flight_id FK, leg_seq, dep_airport_id FK, arr_airport_id FK, aircraft_type_id FK, sched_dep_ts, sched_arr_ts, UNIQUE(flight_id, leg_seq))`
- `required_positions(required_position_id PK, flight_leg_id FK, crew_position_id FK, min_count, UNIQUE(flight_leg_id, crew_position_id))`
- `duty_periods(duty_period_id PK, crew_member_id FK, report_ts, release_ts, UNIQUE(crew_member_id, report_ts) WHERE status = 'ACTIVE')`
- `leg_assignments(leg_assignment_id PK, duty_period_id FK, required_position_id FK, assignment_version, status)`
- `absences(absence_id PK, crew_member_id FK, absence_type, start_ts, end_ts, report_ref UNIQUE)` *(from requirements R08)*
- `roster_swaps(roster_swap_id PK, swap_ref UNIQUE, requested_ts, status)` *(from requirements R09)*
- `swap_items(swap_item_id PK, roster_swap_id FK, outgoing_assignment_id FK, replacement_assignment_id FK NULL, UNIQUE(roster_swap_id, outgoing_assignment_id))` *(from requirements R09)*

Every determinant is now a candidate key. All tables are in 3NF.

### A.5 Lossless check for Form A

The decomposition follows the rule: for each dependency `X → A`, `X` is a key of one new relation.
Each step uses a dependency that holds in the original relation. Join back on the copied keys:

`crew_members ⨝ ranks ⨝ bases ⨝ flight_legs ⨝ duty_periods ⨝ leg_assignments ⨝ required_positions`

The join returns the same rows as `ROSTER_1NF`, with no spurious tuples, because every join uses a
candidate key of the inner relation.

---

## Form B — Flight Leg Qualification Matrix

### B.1 Unnormalized form (UNF)

One row per flight leg. Staffing columns repeat per position. Crew and their credentials sit in one
text cell. Language requirements are fixed columns.

| flight_no | leg_seq | leg_date | route | aircraft | capt_req | fo_req | purser_req | fa_req | arabic_needed | english_level | french_needed | assigned_crew | qualified_crew |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MS301 | 1 | 2026-12-02 | CAI-ASW | B737 | 1 | 1 | 0 | 2 | 2 | 4 | 0 | 1001/CPT; 1002/FO; 1003/FA; 1004/FA | 1001(B737,2030-01-31); 1002(B737,2026-12-11); 1003(A320,2028-06-30) |
| MS301 | 2 | 2026-12-02 | ASW-CAI | B737 | 1 | 1 | 0 | 2 | 2 | 4 | 1 | 1001/CPT; 1002/FO; 1003/FA; 1005/FA | 1001(B737,2030-01-31); 1005(B737,2027-02-28) |
| MS410 | 1 | 2026-12-03 | CAI-HBE | A320 | 1 | 1 | 0 | 1 | 1 | 4 | 0 | 1007/CPT; 1008/FO; 1009/FA | 1007(A320,2029-05-31); 1008(B737,2028-08-01) |

Problems:

- `capt_req`, `fo_req`, `purser_req`, `fa_req` are a repeating group by position.
- `arabic_needed`, `french_needed` are a repeating group by language.
- `route` (`CAI-ASW`) is a composite non-atomic cell packing departure and arrival airports together.
- `assigned_crew` and `qualified_crew` are multi-valued cells. Rating types and expiries hide inside text.
- The row says a leg is staffed even when a pilot lacks the leg's aircraft rating (`MS410`, crew `1008` holds `B737` on an `A320` leg) or holds a rating expiring within 30 days (`MS301`, crew `1002` expires `2026-12-11`). The unnormalized structure cannot enforce or query these rules.

### B.2 First normal form (1NF)

Atomic cells (including splitting `route` into `dep_airport` and `arr_airport`), no repeating groups, one row per fact.

**`LEG_REQ_1NF`** — PK (`flight_no`, `leg_seq`, `leg_date`, `position_code`)

| flight_no | leg_seq | leg_date | position_code | min_count | dep_airport | arr_airport | aircraft | dep_ts |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MS301 | 1 | 2026-12-02 | CPT | 1 | CAI | ASW | B737 | 2026-12-02 08:00 |
| MS301 | 1 | 2026-12-02 | FO | 1 | CAI | ASW | B737 | 2026-12-02 08:00 |
| MS301 | 1 | 2026-12-02 | FA | 2 | CAI | ASW | B737 | 2026-12-02 08:00 |
| MS301 | 2 | 2026-12-02 | CPT | 1 | ASW | CAI | B737 | 2026-12-02 11:00 |
| MS301 | 2 | 2026-12-02 | FO | 1 | ASW | CAI | B737 | 2026-12-02 11:00 |
| MS301 | 2 | 2026-12-02 | FA | 2 | ASW | CAI | B737 | 2026-12-02 11:00 |
| MS410 | 1 | 2026-12-03 | CPT | 1 | CAI | HBE | A320 | 2026-12-03 07:00 |
| MS410 | 1 | 2026-12-03 | FO | 1 | CAI | HBE | A320 | 2026-12-03 07:00 |
| MS410 | 1 | 2026-12-03 | FA | 1 | CAI | HBE | A320 | 2026-12-03 07:00 |

**`LEG_ASSIGN_1NF`** — PK (`flight_no`, `leg_seq`, `leg_date`, `crew_no`)

| flight_no | leg_seq | leg_date | crew_no | crew_name | position_code | assigned_rank | report_ts | release_ts |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MS301 | 1 | 2026-12-02 | 1001 | Nadia Farouk | CPT | CPT | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 1 | 2026-12-02 | 1002 | Omar Selim | FO | FO | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 1 | 2026-12-02 | 1003 | Hala Nabil | FA | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 1 | 2026-12-02 | 1004 | Karim Adel | FA | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 2 | 2026-12-02 | 1001 | Nadia Farouk | CPT | CPT | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 2 | 2026-12-02 | 1002 | Omar Selim | FO | FO | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 2 | 2026-12-02 | 1003 | Hala Nabil | FA | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS301 | 2 | 2026-12-02 | 1005 | Dina Samir | FA | FA | 2026-12-02 06:00 | 2026-12-02 12:30 |
| MS410 | 1 | 2026-12-03 | 1007 | Tarek Mansour | CPT | CPT | 2026-12-03 05:30 | 2026-12-03 10:10 |
| MS410 | 1 | 2026-12-03 | 1008 | Rami Naguib | FO | FO | 2026-12-03 05:30 | 2026-12-03 10:10 |
| MS410 | 1 | 2026-12-03 | 1009 | Salma Ashraf | FA | FA | 2026-12-03 05:30 | 2026-12-03 10:10 |

**`LEG_LANG_1NF`** — PK (`flight_no`, `leg_seq`, `leg_date`, `language_code`)

| flight_no | leg_seq | leg_date | language_code | min_speakers | min_level |
| --- | --- | --- | --- | --- | --- |
| MS301 | 1 | 2026-12-02 | ARA | 2 | 4 |
| MS301 | 1 | 2026-12-02 | ENG | 2 | 4 |
| MS301 | 2 | 2026-12-02 | ARA | 2 | 4 |
| MS301 | 2 | 2026-12-02 | ENG | 2 | 4 |
| MS301 | 2 | 2026-12-02 | FRA | 1 | 3 |
| MS410 | 1 | 2026-12-03 | ARA | 1 | 4 |
| MS410 | 1 | 2026-12-03 | ENG | 1 | 4 |

**`CREW_QUAL_1NF`** — PK (`crew_no`, `qual_code`, `issuer`, `issuance_ref`)

| crew_no | qual_code | aircraft_type | issuer | issuance_ref | issue_date | expiry_date |
| --- | --- | --- | --- | --- | --- | --- |
| 1001 | B737 | B737 | ECAA | TR-1001-2020 | 2020-02-01 | 2030-01-31 |
| 1002 | B737 | B737 | ECAA | TR-1002-2019 | 2019-12-12 | 2026-12-11 |
| 1003 | A320 | A320 | ECAA | TR-1003-2021 | 2021-07-01 | 2028-06-30 |
| 1005 | B737 | B737 | ECAA | TR-1005-2023 | 2023-04-01 | 2027-02-28 |
| 1007 | A320 | A320 | ECAA | TR-1007-2022 | 2022-06-01 | 2029-05-31 |
| 1008 | B737 | B737 | ECAA | TR-1008-2023 | 2023-08-01 | 2028-08-01 |

### B.3 Second normal form (2NF)

| Relation | Partial dependency | Fix |
| --- | --- | --- |
| `LEG_REQ_1NF` | `dep_airport`, `arr_airport`, `aircraft`, `dep_ts` depend on the leg `(flight_no, leg_seq, leg_date)` only, not on `position_code` | Split leg facts from the position requirement. |
| `LEG_ASSIGN_1NF` | `crew_name` and `assigned_rank` depend on `crew_no`; `report_ts` and `release_ts` describe the crew member's duty period rather than the individual leg | Split crew facts, duty facts, and the placement. |
| `LEG_LANG_1NF` | no violation; every attribute depends on the full key | Keep. |
| `CREW_QUAL_1NF` | `aircraft_type` depends on `qual_code` alone | Move `aircraft_type` to the qualification type relation. |

Result:

- `FLIGHT_LEG(flight_no, leg_seq, leg_date → dep_airport, arr_airport, aircraft, dep_ts, arr_ts)`
- `LEG_REQUIREMENT(flight_no, leg_seq, leg_date, position_code → min_count)`
- `CREW(crew_no → crew_name, assigned_rank)`
- `DUTY(crew_no, report_ts → release_ts)`
- `PLACEMENT(flight_no, leg_seq, leg_date, crew_no → report_ts, position_code)`
- `LANG_REQ(flight_no, leg_seq, leg_date, language_code → min_speakers, min_level)`
- `QUAL_TYPE(qual_code → aircraft_type)`
- `CREW_QUAL(crew_no, qual_code, issuer, issuance_ref → issue_date, expiry_date)`

### B.4 Third normal form (3NF)

| Relation | Transitive dependency | Fix |
| --- | --- | --- |
| `FLIGHT_LEG` | `aircraft → family`; `dep_airport / arr_airport → airport_name`; `(flight_no, leg_date) → flight header` | `aircraft_types`, `airports`, `flights`, `flight_legs` |
| `LEG_REQUIREMENT` | `position_code → position_name` | `crew_positions`, `required_positions` |
| `CREW` | `assigned_rank → rank_name` | `ranks`, `crew_members` |
| `PLACEMENT` | `position_code` references `LEG_REQUIREMENT`, `(crew_no, report_ts)` references `DUTY` | `required_positions`, `leg_assignments`, `duty_periods` |
| `QUAL_TYPE`, `CREW_QUAL` | `aircraft_type → family` | `qualification_types`, `crew_qualifications`, `aircraft_types` |

Final tables after renaming:

- `aircraft_types`, `airports`, `flights`, `flight_legs`
- `crew_positions`, `required_positions`
- `ranks`, `crew_members`, `duty_periods`, `leg_assignments`
- `qualification_types`, `crew_qualifications`
- `LEG_LANG_1NF` and `LANG_REQ` have no counterpart table in the approved model. Language coverage is
  a team-level rule (R04, R05), enforced by a transactional check against `crew_qualifications`.
  Documented as an open decision for the client interview (Q11). The row-level data stays inside the
  credential table, so no information is lost.

### B.5 Anomaly examples removed by the proof

| Anomaly | Before | After |
| --- | --- | --- |
| Update | Change a base airport and touch every crew and leg row | Update one `bases` row |
| Insert | Cannot add an aircraft type before a leg uses it | Insert into `aircraft_types` alone |
| Delete | Delete the last crew member on a leg and lose the leg and its minimum staffing | Leg and `required_positions` survive |
| Update | Rename a position in every leg row | Update one `crew_positions` row |

### B.6 Coverage check

| Requirement | Status |
| --- | --- |
| UNF to 1NF to 2NF to 3NF, step by step | Sections A.2 to A.4 and B.2 to B.4 |
| Two complex raw forms | Monthly Crew Roster Sheet, Flight Leg Qualification Matrix |
| Repeating groups removed | Leg groups, qualification cells, position columns, language columns |
| Transitive dependencies removed | Rank, base, aircraft, qualification type, position |
| Lossless join argument | Section A.5 |
| Result matches the conceptual model | Section A.4 line by line |

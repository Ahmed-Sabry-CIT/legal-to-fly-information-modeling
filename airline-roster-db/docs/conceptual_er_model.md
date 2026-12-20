# Legal to Fly — Conceptual E-R Model (Days 5–7)

**Prepared by** Saeed Nadeem Saeed Shaarawy
**Student ID** 931230139
**Dates** 7–9 December 2026
**Diagrams delivered** 11 December 2026

This document defines the conceptual model of the crew rostering system. It builds on the frozen
requirements in [requirements_analysis.md](requirements_analysis.md). Entity names, uniqueness rules
and relationship sentences come from that document. Section references use the form `R01`–`R10`
from the rule enforcement matrix.

Diagrams:

1. [Conceptual E-R Diagram — Crow's Foot](diagrams/er_conceptual.svg)
2. [Normalization Transformation Diagram — UNF to 3NF](diagrams/normalization_transformation.svg)
3. [Weak Entity and Ternary Relationship Resolution](diagrams/weak_entity_resolution.svg)

The step-by-step normalization proof is in [normalization.md](normalization.md).

## 1. Scope

The model covers one airline and one operating month. Scope boundaries:

| In scope | Out of scope |
| --- | --- |
| Pilots and cabin crew, ranks, home bases | Payroll, training records, leave entitlement |
| Qualifications with issue and expiry dates | Licence issuing authority portals |
| Flights, flight legs, aircraft types, airports | Aircraft maintenance and tail-number tracking |
| Minimum staffing per leg and position | Publication of the final roster to crew devices |
| Duty periods, rest windows, assignments | Fatigue risk scoring models |
| Absences (sick, training, vacation) and roster swaps | Union seniority bidding rules |

Assumptions follow the client interview and stay open until the client confirms them (Q1–Q12 in
the requirements document).

## 2. Notation standards

- Crow's Foot for the full model. Chen notation for the weak entity and ternary resolution diagram.
- Cardinality is written as `0..1`, `0..*`, `1..1`, `1..*`.
- Table names are plural snake_case. Primary keys are `<singular>_id`.
- A relationship sentence is two sentences: one for each direction.
- Times are time-zone-aware instants. Intervals are half-open `[start, end)`.

## 3. Entity catalog

| # | Entity | Primary key | Business uniqueness | Type |
| --- | --- | --- | --- | --- |
| 1 | `ranks` | `rank_id` | Rank code | Strong |
| 2 | `airports` | `airport_id` | Airport code | Strong |
| 3 | `bases` | `base_id` | Base code; one airport per base | Strong |
| 4 | `crew_members` | `crew_member_id` | Employee number | Strong |
| 5 | `aircraft_types` | `aircraft_type_id` | Aircraft type code | Strong |
| 6 | `qualification_types` | `qualification_type_id` | Qualification code; optional aircraft type | Strong |
| 7 | `crew_qualifications` | `crew_qualification_id` | Crew, type, issuer, issuance reference | Strong (dependent on crew) |
| 8 | `crew_positions` | `crew_position_id` | Position code | Strong |
| 9 | `flights` | `flight_id` | Carrier, flight number, operating date, occurrence | Strong |
| 10 | `flight_legs` | `flight_leg_id` | Flight and leg sequence number | Strong (dependent on flight) |
| 11 | `required_positions` | `required_position_id` | Flight leg and crew position | Strong (dependent on leg) |
| 12 | `duty_periods` | `duty_period_id` | Crew and report timestamp | **Weak** — owner `crew_members` |
| 13 | `leg_assignments` | `leg_assignment_id` | Duty, required position, version | Strong |
| 14 | `absences` | `absence_id` | Absence report reference | Strong |
| 15 | `roster_swaps` | `roster_swap_id` | Swap request reference | Strong |
| 16 | `swap_items` | `swap_item_id` | Swap and outgoing assignment version | **Weak** — owner `roster_swaps` |

Every entity gets a surrogate key for stable references. The business uniqueness rule is enforced
by a `UNIQUE` constraint, as stated in the requirements document.

## 4. Core relationships

| # | Relationship | Cardinality | Rule |
| --- | --- | --- | --- |
| 1 | `ranks` — `crew_members` | 1 : 0..* | Each rank may classify zero or more crew members. Each crew member must have exactly one rank. |
| 2 | `airports` — `bases` | 1 : 0..* | Each airport may host zero or more bases. Each base must be located at exactly one airport. |
| 3 | `bases` — `crew_members` | 1 : 0..* | Each base may be the home base of zero or more crew members. Each crew member must have exactly one home base. |
| 4 | `ranks` — `crew_positions` | 0..* : 0..* | Each rank may qualify for zero or more positions. Each position may accept zero or more ranks (resolved in the logical schema by the associative table `rank_position_eligibilities`). |
| 5 | `crew_members` — `crew_qualifications` | 1 : 0..* | Each crew member may hold zero or more credential records. Each credential record must belong to exactly one crew member. |
| 6 | `qualification_types` — `crew_qualifications` | 1 : 0..* | Each qualification type may categorize zero or more credential records. Each credential record must have exactly one qualification type. |
| 7 | `aircraft_types` — `qualification_types` | 0..1 : 0..* | Each aircraft type may have zero or more associated qualification types. Each qualification type may reference zero or one aircraft type, and a type rating must reference one. |
| 8 | `flights` — `flight_legs` | 1 : 1..* | Each scheduled flight must contain one or more legs. Each leg must belong to exactly one flight. |
| 9 | `airports` — `flight_legs` (departure) | 1 : 0..* | Each airport may be the departure airport for zero or more legs. Each leg must have exactly one departure airport. |
| 10 | `airports` — `flight_legs` (arrival) | 1 : 0..* | Each airport may be the arrival airport for zero or more legs. Each leg must have exactly one arrival airport. |
| 11 | `aircraft_types` — `flight_legs` | 1 : 0..* | Each aircraft type may be planned for zero or more legs. Each scheduled leg must have exactly one planned aircraft type. |
| 12 | `flight_legs` — `required_positions` | 1 : 0..* | Each leg may have zero or more required position records in draft. Each required position record must belong to exactly one leg. |
| 13 | `crew_positions` — `required_positions` | 1 : 0..* | Each crew position may appear in zero or more required position records. Each required position record must specify exactly one crew position. |
| 14 | `crew_members` — `duty_periods` | 1 : 0..* | Each crew member may work zero or more duty periods. Each duty period must belong to exactly one crew member. |
| 15 | `duty_periods` — `leg_assignments` | 1 : 0..* | Each duty period may contain zero or more leg assignments. Each leg assignment must belong to exactly one duty period. |
| 16 | `required_positions` — `leg_assignments` | 1 : 0..* | Each required position may be filled by zero or more assignment records across roster versions. Each assignment must fill exactly one required position. |
| 17 | `crew_members` — `absences` | 1 : 0..* | Each crew member may report zero or more absences. Each absence must concern exactly one crew member. |
| 18 | `roster_swaps` — `swap_items` | 1 : 1..* | Each submitted swap must contain one or more swap items. Each swap item must belong to exactly one swap. |
| 19 | `leg_assignments` — `swap_items` (outgoing) | 1 : 0..* | Each assignment version may be outgoing in zero or more swap items. Each swap item must reference exactly one outgoing assignment version. |
| 20 | `leg_assignments` — `swap_items` (replacement) | 0..1 : 0..1 | Each assignment version may be the replacement of zero or one swap item. Each swap item may reference zero or one replacement and must reference one after approval. |

## 5. Weak entity resolution

Two entities have no identity of their own.

| Weak entity | Owner | Partial key | Resolution |
| --- | --- | --- | --- |
| `duty_periods` | `crew_members` | report timestamp | The natural key is (`crew_member_id`, `report_ts`). Add a surrogate `duty_period_id`. A crew member cannot have two duties with the same report time. A duty cannot exist without a crew member. |
| `swap_items` | `roster_swaps` | outgoing assignment version | The natural key is (`roster_swap_id`, `outgoing_assignment_id`). Add a surrogate `swap_item_id`. A swap item cannot exist without a swap. |

`flight_legs`, `required_positions` and `crew_qualifications` also depend on an owner for identity.
The model promotes each one to its own relation with a surrogate key, because other relations
reference it directly. This is the standard upgrade of a weak entity when it takes part in many
relationships. See Part 3 of the weak entity and ternary resolution diagram.

## 6. Ternary and associative relationship resolution

The raw roster form shows one crew member placed in one position on one leg inside one duty.
Three facts meet in one row: crew member, leg position, and duty period. A ternary relationship
`ASSIGNS` resolves into the associative entity `leg_assignments`.

| From (raw) | Resolved relation | Key |
| --- | --- | --- |
| Crew × Leg × Position row | `leg_assignments` | `leg_assignment_id`, with `required_position_id` and `duty_period_id` as foreign keys |
| Crew × Leg assignment version | `swap_items` | `swap_item_id`, with outgoing and replacement assignment foreign keys |
| Leg × Position minimum headcount | `required_positions` | `required_position_id`, unique on (`flight_leg_id`, `crew_position_id`) |

Why the associative entity is necessary:

- The same crew member can work the same leg in two roster versions. The version column keeps history.
- The same position on a leg can need more than one person, for example two flight attendants.
  `required_positions.min_count` holds the number, and each placement is one `leg_assignments` row.
- A swap changes a placement, not a crew member. `swap_items` points to assignment versions, so the
  audit trail survives.

Constraint: at most one active placement per crew member and leg. Because PostgreSQL forbids
cross-table joins inside `CREATE UNIQUE INDEX`, this invariant is enforced in the physical DDL
by a `BEFORE INSERT OR UPDATE` trigger (`trg_leg_assignments_unique_active_crew_leg`, raising
`SQLSTATE 23505`) while keeping `leg_assignments` in strict 3NF. This is the `R05` staffing rule.

## 7. Where each business rule lives

The enforcement layer matrix from the requirements document maps onto this model as follows.

| Rule | Model element | Enforcement |
| --- | --- | --- |
| R01 · Valid records | `CHECK (end_ts > start_ts)`, `CHECK (min_count > 0)`, `UNIQUE` business keys | DDL |
| R02 · Rest and overlap | `duty_periods` interval per crew member | Exclusion constraint plus transactional check |
| R03 · Cumulative duty | `duty_periods` report and release timestamps | Transactional calculation against the duty policy |
| R04 · Credentials | `crew_qualifications` dates against `flight_legs` times | Transactional check; query for 30-day expiry alerts |
| R05 · Staffing and rank | `required_positions` against `leg_assignments`, plus `rank_position_eligibilities` | `BEFORE` uniqueness trigger (`23505`) plus transactional rank/headcount check |
| R06 · Duty coverage | `leg_assignments` to `required_positions` to `flight_legs` inside the duty window | Foreign keys plus transactional time check |
| R07 · Home base | `crew_members.home_base_id` against leg airports | Transactional validation against the base policy |
| R08 · Sick calls | `absences` overlap with future `leg_assignments` | Save and flag in one transaction |
| R09 · Roster swaps | `roster_swaps` and `swap_items` version history | Atomic apply, serialized per crew and leg |
| R10 · Schedule changes | Changed `flight_legs` rows and open assignment exceptions | Save and flag, validate before release |

## 8. Design decisions and rejected alternatives

| Decision | Reason |
| --- | --- |
| Keep `crew_qualifications` as many rows per crew member | Renewals overlap and history must stay auditable. |
| Separate `required_positions` from `leg_assignments` | The minimum headcount is a requirement. The placement is a fact. A leg can be short of crew. |
| Keep `duty_periods` separate from `flight_legs` | One duty can cover several legs with briefing, waits and release. |
| Surrogate keys plus `UNIQUE` business keys | Stable references for foreign keys, and duplicate prevention at the business level. |
| No `crew_ranks` many-to-many table | A crew member holds one rank at a time under the draft rules. |

Rejected: fixed captain and first officer columns on `flight_legs` (variable staffing), one duty per
leg (breaks rest and duty totals), a single `expiry_date` per crew member (loses renewal history),
and overwriting an assignment during a swap (loses audit).

## 9. Coverage check

| Diagram requirement | Where |
| --- | --- |
| Conceptual E-R diagram, Chen and Crow's Foot | `er_conceptual.svg` (Crow's Foot), `weak_entity_resolution.svg` (Chen) |
| Step-by-step normalization UNF to 3NF on two raw forms | `normalization.md`, `normalization_transformation.svg` |
| Weak entity and ternary relationship resolution | `weak_entity_resolution.svg`, sections 5 and 6 above |

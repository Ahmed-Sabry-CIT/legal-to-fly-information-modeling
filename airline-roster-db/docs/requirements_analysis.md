# Legal to Fly — Days 1 & 2 Requirements Analysis

**Prepared by** Youssef Mohamed Ahmed Mahmoud  
**Student ID** 931230373  
**Dates** 3–4 December 2026

## Day 1 — Business Problem and Scope

An airline must assign enough pilots and cabin crew to every flight leg. Each crew member must be eligible for the assigned position, hold the required qualifications, and have enough rest before starting duty. A leg may appear fully staffed even when a pilot's aircraft rating has expired, a crew member is scheduled for overlapping duties, or someone has called in sick.

Changes can create problems after a roster is prepared. For example, a delay may leave a crew member with less than 12 hours of rest before the next duty. An aircraft substitution may require a different type rating. A replacement for a sick crew member may already be assigned to another leg.

The proposed system will record scheduled flights and legs, minimum staffing by position, crew duties, qualifications, assignments, absences, and swaps. It will help planners find unfilled positions, check crew eligibility before confirming assignments, and identify assignments that need review after a schedule or roster change.

## Day 2 — Client Interview Questions

| # | Question |
|---|---|
| 1 | When a duty includes several flight legs, when does it begin and end? Do briefing, waits between legs, and post-flight tasks count? |
| 2 | Is the 12-hour minimum rest measured from release at the end of one duty to report time for the next? When is longer rest required? |
| 3 | What cumulative duty-hour limits apply to pilots and cabin crew? Are they measured over calendar periods or rolling windows? |
| 4 | How do reserve, training, and travel as a passenger for repositioning count toward duty hours? |
| 5 | Must crew members leave from and return to their home base on every duty, or does the rule apply to a multi-day trip? |
| 6 | Can crew members from different bases swap assignments? Who approves the swap and any required repositioning? |
| 7 | If a crew member calls in sick after the first leg of a multi-leg duty, which remaining legs need a replacement and how should completed work be recorded? |
| 8 | Must aircraft ratings, medical certificates, and required language qualifications cover the full leg or the full duty? What cutoff and time zone apply to date-only expiries? |
| 9 | When a qualification and its renewal overlap, can either record establish eligibility? What happens if one is revoked before expiry? |
| 10 | What determines the minimum staffing for each position on a leg? Can a higher-ranked crew member fill a lower-ranked position? |
| 11 | Is language coverage checked for individual positions or across the cabin crew as a whole? How many speakers are needed and at what proficiency level? |
| 12 | When a leg is delayed or its aircraft type changes, who reviews affected assignments and decides whether to reassign crew? |

## Day 2 — Initial Modeling Assumptions

The 12-hour minimum rest is part of the project baseline. The remaining details below are working assumptions or open decisions for the client interview.

| Topic | Initial assumption or open decision |
|---|---|
| Flights and duties | A flight can contain multiple legs. A crew member can work several legs within one duty, with one report time and one release time. |
| Minimum rest | The draft measures elapsed rest from the previous duty's release to the next duty's report. Confirm any situations requiring longer rest. |
| Cumulative duty | The system must support cumulative duty limits. Numerical caps, measurement windows, and how activities count toward the limit require confirmation. |
| Home base | Each crew member has one recorded home base for initial scheduling. Confirm whether origin and return rules apply per duty or per trip. |
| Qualifications | Keep each issuance or renewal with its own validity dates. The draft requires applicable credentials to cover the full scheduled leg and retains overlapping records. Confirm validity boundaries and revocation handling. |
| Staffing | Each leg has a minimum headcount by required position. Draft rosters can contain vacancies. Planners resolve flagged vacancies before publication. |
| Sick calls | Record absences when reported, preserve completed assignments, and flag affected future legs. Check proposed replacements for position eligibility, availability, qualifications, and rest. |
| Swaps | Record swaps as requests pending approval. Recheck affected assignments for position eligibility, qualifications, rest, availability, applicable home-base rules, and staffing before approval. |

## Day 3 — Entity Classes and Identity

Each entity has a stable internal identifier. The business uniqueness criteria below identify duplicate facts independently of that identifier.

| Entity | Instance identity | Business uniqueness |
| --- | --- | --- |
| Crew Member | One pilot or cabin crew employee | Employee number |
| Rank | One crew grade | Rank code |
| Airport | One scheduled airport | Airport code within the agreed code system |
| Base | One crew home-base location | Base code |
| Aircraft Type | One aircraft model or rating category used for scheduling | Aircraft type code |
| Qualification Type | One credential category, such as a type rating, language level, or medical class | Qualification code |
| Crew Qualification | One issue or renewal of a credential for one crew member | Crew, qualification type, issuing authority, and issuance reference |
| Flight | One dated flight occurrence | Carrier, flight number, operating date, and occurrence number |
| Flight Leg | One scheduled movement within a flight occurrence | Flight and leg sequence number |
| Crew Position | One assignable operating role | Position code |
| Required Position | Minimum staffing for one position on one leg | Leg and position |
| Duty Period | One continuous report-to-release interval for one crew member | Crew and report timestamp among active duties |
| Leg Assignment | One version of a crew placement in a required position within a duty | Duty, required position, and version; at most one active placement per crew member and leg |
| Absence | One reported interval of crew unavailability | Absence report reference |
| Roster Swap | One request to transfer or exchange roster placements | Swap request reference |
| Swap Item | One outgoing placement and its replacement within a swap | Swap and outgoing assignment version |

## Day 3 — Two-Sentence Relationship Rules

| Relationship | First direction | Reverse direction |
| --- | --- | --- |
| Rank / Crew Member (classifies) | Each rank may classify zero or more crew members. | Each crew member must have exactly one rank. |
| Airport / Base (hosts) | Each airport may host zero or more bases. | Each base must be located at exactly one airport. |
| Base / Crew Member (assigned home base) | Each base may be the home base of zero or more crew members. | Each crew member must have exactly one home base. |
| Rank / Crew Position (eligible for) | Each rank may qualify for zero or more positions. | Each position may accept zero or more ranks in the draft catalog. |
| Crew Member / Crew Qualification (holds) | Each crew member may hold zero or more credential records. | Each credential record must belong to exactly one crew member. |
| Qualification Type / Crew Qualification (categorizes) | Each qualification type may categorize zero or more credential records. | Each credential record must have exactly one qualification type. |
| Aircraft Type / Qualification Type (type rating) | Each aircraft type may have zero or more associated qualification types. | Each qualification type may reference zero or one aircraft type, and a type rating must reference one. |
| Flight / Flight Leg (contains) | Each scheduled flight must contain one or more legs. | Each leg must belong to exactly one flight. |
| Airport / Flight Leg (departure) | Each airport may be the departure airport for zero or more legs. | Each leg must have exactly one departure airport. |
| Airport / Flight Leg (arrival) | Each airport may be the arrival airport for zero or more legs. | Each leg must have exactly one arrival airport. |
| Aircraft Type / Flight Leg (planned type) | Each aircraft type may be planned for zero or more legs. | Each scheduled leg must have exactly one planned aircraft type. |
| Flight Leg / Required Position (requires) | Each leg may have zero or more required position records in draft and must have one or more before publication. | Each required position record must belong to exactly one leg. |
| Crew Position / Required Position (specifies role) | Each crew position may appear in zero or more required position records. | Each required position record must specify exactly one crew position. |
| Crew Member / Duty Period (works) | Each crew member may work zero or more duty periods. | Each duty period must belong to exactly one crew member. |
| Duty Period / Leg Assignment (contains) | Each duty period may contain zero or more leg assignments. | Each leg assignment must belong to exactly one duty period. |
| Required Position / Leg Assignment (filled by) | Each required position may be filled by zero or more assignment records across roster versions. | Each assignment must fill exactly one required position. |
| Crew Member / Absence (reports) | Each crew member may report zero or more absences. | Each absence must concern exactly one crew member. |
| Roster Swap / Swap Item (contains) | Each submitted swap must contain one or more swap items. | Each swap item must belong to exactly one swap. |
| Leg Assignment / Swap Item (outgoing) | Each assignment version may be outgoing in zero or more swap items, subject to at most one approved outgoing replacement. | Each swap item must reference exactly one outgoing assignment version. |
| Leg Assignment / Swap Item (replacement) | Each assignment version may be the resulting replacement of zero or one swap item. | Each swap item may reference zero or one resulting assignment version and must reference one after approval. |

## Day 3 — Business Rules and Enforcement

Use half-open intervals [start, end) for overlap checks. With the draft full-leg rule, a credential that expires exactly at arrival covers the leg. Confirm these scheduling conventions in the interview. Apply changes involving overlapping crew or legs within a consistent transaction.

| Rule | Decision or assumption | Primary enforcement | Audit or interview follow-up |
| --- | --- | --- | --- |
| R01 · Valid records | End follows start on duties, absences, and credentials. Minimum headcount is positive. | DDL checks, foreign keys, and unique keys. | Reject invalid imports with a specific error. |
| R02 · Rest and overlap | Require at least 12 elapsed hours from prior release to next report. Active duties cannot overlap. | Exclusion constraint for overlaps; transactional rest check on both sides of a changed duty. | Exactly 12 hours passes. 11 h 59 min fails. Q1–2. |
| R03 · Cumulative duty | Limit policy is required. Cap, window, and activity credits await confirmation. | Transactional calculation against the agreed policy at confirmation and after duty changes. | Report totals by crew and window. Q3–4. |
| R04 · Credentials | Draft requires applicable ratings, medical and individual language credentials to cover the full leg. Record renewal and revocation history. | Transactional check of credentials, type, and relevant effective dates. | Flag expiries within 30 days where an assignment extends beyond expiry. Q8–9, Q11. |
| R05 · Staffing and rank | Require each leg to have position requirements and enough distinct eligible crew at publication. Allow gaps in drafts. | Unique active crew/leg placement; transactional rank, minimum headcount, and team language checks. | Report missing headcount by leg and position. Q10–11. |
| R06 · Duty coverage | Use the crew member of the associated duty. The scheduled leg must fit inside that duty. Store time-zone-aware timestamps and compare instants. | Foreign keys and transactional time check. | Recheck after delays; confirm date-only expiry cutoff with Q8. |
| R07 · Home base | Start and return at the home base under the applicable duty or trip policy. Scope and repositioning permissions await confirmation. | Transactional validation against the agreed home-base policy. | Report departure and return mismatches. Q5–6. |
| R08 · Sick calls | Save the absence, preserve completed work, and flag overlapping future assignments for replacement. | Save and flag in one transaction; validate replacements before confirmation. | List unresolved absences and affected staffing gaps. Q7. |
| R09 · Roster swaps | Validate the entire requested exchange and retain all superseded assignment versions. | Apply all approved substitutions atomically; serialize competing changes to affected crew and legs. | Audit outgoing and incoming placements and approval status. Q6. |
| R10 · Schedule changes | Recheck affected future assignments on aircraft, time, or credential changes. | Save changed operational facts and flag exceptions; validate before release. | List open exceptions and affected legs. Q12. |

## Day 3 — Rejected Design Alternatives

| Alternative | Reason for rejection |
|---|---|
| Fixed position columns on each leg | Minimum headcount and position types vary. Requirement records and separate assignments support variable staffing and vacancy reporting. |
| Treat each flight leg as a duty | Briefing, waits, and release can span several legs. Separate duties for each leg distort rest gaps and cumulative totals. |
| Keep only the latest qualification expiry | Renewals can overlap and prior eligibility must remain auditable. Retain individual issuances. |
| Overwrite the assigned crew member during a swap | An assignment history is needed to trace the original placement and its approved replacement. |
| Put all checks in row-level constraints | Rest, cumulative duty, and staffing rely on multiple records. Use relational constraints and transactional checks, with audit queries for exceptions. |
| Reject a sick report if the current roster becomes invalid | The report must be recorded promptly. Keep completed work and flag future legs that need reassignment. |

## Day 4 — Required Diagrams

1. [Business Context and Stakeholder Use Cases](../diagrams/use_case_diagram.svg)
2. [Client Assumptions and Rule Enforcement Decision Matrix](../diagrams/rule_enforcement_matrix.svg)
3. [Entity-Relationship Cardinality Sentence Map](../diagrams/cardinality_sentence_map.svg). Read the two-sentence rules alongside the Crow’s Foot relationships.

The coverage and staffing rules in this document are project requirements and proposed modeling choices. Interview questions remain open until the client confirms them.

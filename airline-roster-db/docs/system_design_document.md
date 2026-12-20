# Legal to Fly: Airline Crew Rostering — System Design Document

**Deliverable 5 (Bonus · 5 Marks) — Production Service Architecture**  
**Project Idea #3:** Legal to Fly: Airline Crew Rostering & Regulatory Compliance  
**Core Database Reference:** 17 Strict-3NF Tables (`airline-roster-db/sql/01_schema.sql`), Rules `R01`–`R10`, Queries `MQ1`–`MQ3` & `EQ4`–`EQ9`  
**Team (Ordered by ID):** Ahmed Sabry Hamza Heikal (`931230030`), Saeed Nadeem Saeed Shaarawy (`931230139`), Shehab Hossam El-Din Helmy Mohamed (`931230153`), Youssef Mohamed Ahmed Mahmoud (`931230373`), Mostafa Makkawy Mohamed (`931250616`), Youssef Eid Helal (`931250648`)

---

## 1. Business-Area Services & Table Ownership

To evolve the **Legal to Fly** 17-table relational database into a production airline operations platform without creating one service per table, the domain is decomposed into **5 cohesive business-area microservices**. Each service owns an exclusive subset of the core 3NF tables in its own PostgreSQL 15+ database (**Database per Service**), with cross-service references maintained via validated logical IDs and domain events.

### 1.1 Service Responsibilities & Main Operations

| # | Service | Responsibility (One Sentence) | Owned Tables | Main Operations |
|---|---|---|---|---|
| **1** | **Crew Directory & Eligibility Service** (`crew-directory-service`) | Maintains crew personnel profiles, operational ranks, home bases, and the rank-to-position eligibility matrix (`R05`, `R07`). | `ranks`, `bases`, `crew_positions`, `rank_position_eligibilities`, `crew_members` **(5)** | `RegisterCrewMember`, `DeactivateCrewMember` (soft retirement), `DefineRankEligibility`, `VerifyRankEligibility`, `GetCrewHomeBase` |
| **2** | **Qualification & Licensing Service** (`qualification-service`) | Tracks aviation qualification types and auditable crew credentials (aircraft type ratings, Class 1 medicals, ICAO languages, safety certs), including overlapping renewals, revocations, and 30-day expiry alerts (`R04`, `Q9`, `MQ3`). | `qualification_types`, `crew_qualifications` **(2)** | `IssueOrRenewQualification`, `RevokeQualification` (triggers `R10`), `ValidateCredentials` (batch/single), `FindExpiringCredentials30d`, `UploadCertificatePdf` (S3) |
| **3** | **Flight Schedule & Staffing Service** (`flight-ops-service`) | Manages the airline's airport network, fleet aircraft types, scheduled flights, individual flight legs, and per-leg minimum staffing headcounts (`R05`, `R10`). | `airports`, `aircraft_types`, `flights`, `flight_legs`, `required_positions` **(5)** | `PublishFlightSchedule`, `SetRequiredPositions`, `RetimeFlightLeg` (`R10`), `SubstituteLegAircraft` (`R10`), `GetLegStaffingSpec` |
| **4** | **Duty & Roster Execution Service** (`rostering-service`) | Plans non-overlapping crew duty periods (`R02` GiST), validates 12-hour rest windows and monthly cumulative duty hours (`R03`), and manages versioned crew-to-leg placements and flagged exceptions (`R05`, `R06`). | `duty_periods`, `leg_assignments` **(2)** | `CreateDutyPeriod`, `AssignCrewToLeg`, `CheckDutyRestGap` (12h00m/11h59m), `ExecuteSwapAssignments` (`v1→v2`), `FlagAffectedAssignments`, `QueryMQ1Candidates`, `QueryMQ2Vacancies`, `ComputeMonthlyHours` |
| **5** | **Disruption & Roster Swap Service** (`swap-disruption-service`) | Records mid-month sick/training/vacation absences without blocking operational reporting (`R08`) and orchestrates atomic roster swap approvals with immutable chained audit history (`R09`). | `absences`, `roster_swaps`, `swap_items` **(3)** | `ReportAbsence` (`SICK`/`TRAINING`/`VACATION`/`OTHER`), `SubmitSwapRequest` (`PENDING`), `ApproveRosterSwap` (Saga orchestrator), `RejectOrCancelSwap`, `GetSwapChainHistory` (`EQ6`) |

> **Stateless Async Worker (Owns 0 Core Tables):** A lightweight **Notification & Audit Worker** subscribes to Kafka events (`SwapApproved`, `AssignmentFlagged`, `CredentialExpiring30d`) to dispatch Twilio SMS / SendGrid email alerts and persist immutable compliance logs.

### 1.2 Complete 17-Table Ownership Matrix (100% Partition Check)

Every physical 3NF table from `sql/01_schema.sql` belongs to **exactly one** owner service (`5 + 2 + 5 + 2 + 3 = 17` tables; zero shared-write tables, zero unowned tables):

| # | Core 3NF Table | Owner Service | # | Core 3NF Table | Owner Service |
|---:|---|---|---:|---|---|
| 1 | `ranks` | Crew Directory & Eligibility | 10 | `flights` | Flight Schedule & Staffing |
| 2 | `bases` | Crew Directory & Eligibility | 11 | `flight_legs` | Flight Schedule & Staffing |
| 3 | `crew_positions` | Crew Directory & Eligibility | 12 | `required_positions` | Flight Schedule & Staffing |
| 4 | `crew_members` | Crew Directory & Eligibility | 13 | `duty_periods` | Duty & Roster Execution |
| 5 | `rank_position_eligibilities` | Crew Directory & Eligibility | 14 | `leg_assignments` | Duty & Roster Execution |
| 6 | `qualification_types` | Qualification & Licensing | 15 | `absences` | Disruption & Roster Swap |
| 7 | `crew_qualifications` | Qualification & Licensing | 16 | `roster_swaps` | Disruption & Roster Swap |
| 8 | `airports` | Flight Schedule & Staffing | 17 | `swap_items` | Disruption & Roster Swap |
| 9 | `aircraft_types` | Flight Schedule & Staffing | — | **Total Verified** | **17 / 17 Tables (1 Owner Each)** |

---

## 2. Production System Architecture Diagram

![Legal to Fly System Architecture](diagrams/bonus_system_architecture.svg)

**Key Architectural Highlights:**
- **Clients:** Crew Mobile App (view roster, request swaps, report sick calls), Operations Web Portal (Roster Planner & Operations Controller), and Admin & Compliance Console (Qualification Admin & Compliance Officer).
- **Edge & Infrastructure:** Kong/NGINX **API Gateway** (TLS 1.3, OIDC JWT verification, RBAC route guards, rate limiting, idempotency), **Redis Cluster** (read-through cache for hot lookups `airports`, `aircraft_types`, `ranks`, `rank_position_eligibilities`, MQ1/MQ2 projections), and **Apache Kafka** (asynchronous event bus with Dead-Letter Queues).
- **External Systems:** **Keycloak / Azure AD** (OIDC Identity Provider), **Twilio SMS / SendGrid Email** (crew alerts & 30-day expiry warnings), **AWS S3 / MinIO** (pre-signed storage for Class 1 Medical PDFs, licenses, sick notes), and **IATA/ICAO Airport & IANA Timezone API** (syncs `airports` metadata).

---

## 3. Cross-Service Communication & Query Resolution

Because each of the 5 services owns an isolated PostgreSQL database, cross-service SQL `JOIN` statements are replaced by a **hybrid communication model**: **synchronous gRPC/REST** where strong real-time consistency is safety-critical, and **asynchronous Kafka events + cached/CQRS projections** for decoupling operational disruptions and read-heavy compliance queries.

### 3.1 How Idea #3 Query `MQ1` Is Answered Across Services

**Target Query (`MQ1`):** *"Find crew qualified for aircraft `A` (`B77W`) who have at least 12 hours of rest before flight leg `L` (Leg 3, `MS 985 LHR→JFK`)."*  
This query requires data owned by **all 5 services**: leg timing & required positions (`Flight Schedule`), active crew & rank eligibility (`Crew Directory`), active type rating & medical coverage (`Qualification`), prior duty release & active placements (`Duty & Roster`), and overlapping sick/training intervals (`Disruption & Swap`).

1. **Orchestration Entry (`Duty & Roster Execution Service`):** Operations Portal sends `GET /api/v1/roster/legs/{L}/eligible-candidates?min_rest_hours=12`.
2. **Flight & Open-Slot Discovery (Sync gRPC + Local DB):** `Duty & Roster` calls `Flight Schedule` (`gRPC: GetLegStaffingSpec(L)`) to obtain `aircraft_type=B77W`, `[sched_dep_ts, sched_arr_ts)`, and `required_positions`, then subtracts local `ACTIVE` placements in `rostering_db` to identify open seats (e.g., Leg 3 open `FO` and `FA`).
3. **Candidate Pool via Replicated Cache (Async Copy in Redis):** Rather than issuing N+1 synchronous calls, `Duty & Roster` reads a local Redis/CQRS projection of active `crew_members` and `rank_position_eligibilities` kept up-to-date asynchronously by `CrewUpdated` / `RankEligibilityUpdated` events from `Crew Directory`.
4. **Rest & Duty-Overlap Filtering (Local `rostering_db`):** Locally evaluates `MAX(release_ts) <= sched_dep_ts` (`≥ 12h00m` passes, excluding Crew 7 at `2.50h`), no overlapping `ACTIVE`/`COMPLETED` duty (`[start, end)`), and not already `ACTIVE` on Leg `L`.
5. **Strong-Consistency Credential & Absence Verification (Batched Sync gRPC):** For the shortlisted rested candidates, `Duty & Roster` executes **two parallel batched gRPC calls** (avoiding stale safety decisions):
   - `Qualification Service` → `BatchValidateCredentials(candidate_ids, B77W, dep_date_utc, arr_date_utc)` (verifies active `TYPE_RATING` + `MEDICAL` covering the full leg; excludes Crew 9 `A320`-only).
   - `Disruption & Swap Service` → `BatchCheckAbsenceOverlap(candidate_ids, [sched_dep_ts, sched_arr_ts))` (excludes any crew with overlapping `absences`).
6. **Result:** Returns the exact 3 compliant candidates (Crews 6, 8, 15) in `< 40 ms` with zero cross-DB joins and zero stale credential risk. *(Similarly, **`MQ3`** runs as a daily scheduled CQRS read projection joining `CredentialExpiring30d` events from Qualification Service with live future `leg_assignments` in Rostering Service.)*

### 3.2 Direct Request–Response vs. Asynchronous Domain Events

| Communication Pattern | Producer / Caller | Consumer / Callee | Protocol & Payload / Event | Why This Pattern? |
|---|---|---|---|---|
| **Sync (Request/Response)** | Disruption & Swap | Flight Schedule | `gRPC: GetLegMetadata(req_pos_ids)` | Needs authoritative current aircraft type & leg window before swap approval. |
| **Sync (Request/Response)** | Disruption & Swap | Crew Directory | `gRPC: VerifyRankEligibility(crew, pos)` | Immediate pass/fail check against `rank_position_eligibilities` (`R05`). |
| **Sync (Request/Response)** | Disruption & Swap / Roster | Qualification | `gRPC: ValidateCredentials(crew, ac, dates)` | Aviation safety requires fail-closed live check of active ratings & medicals (`R04`). |
| **Sync (Request/Response)** | Disruption & Swap | Duty & Roster | `gRPC: ExecuteSwapAssignments(...)` | Enforces `12h` rest (`R02`), `R05`/`R06` guards, and commits `v1→v2` atomically. |
| **Async (Event)** | Disruption & Swap | Duty & Roster, Notif | `Kafka: AbsenceReported(crew, start, end)` | Mirrors `R08` trigger: absence saves immediately; Rostering flags overlapping `ACTIVE` legs (`FLAGGED`). |
| **Async (Event)** | Flight Schedule | Duty & Roster, Redis | `Kafka: FlightLegRetimed`, `LegAircraftSubstituted` | Mirrors `R10` trigger: decouples flight edits from re-evaluating & flagging affected placements. |
| **Async (Event)** | Qualification | Duty & Roster, Notif | `Kafka: QualificationRevoked`, `CredentialExpiring30d` | Mirrors `R10` & `MQ3`: triggers `FLAGGED` review & dispatches 30-day renewal alerts. |
| **Async (Event)** | Disruption & Swap | Redis, Notification | `Kafka: SwapApproved(swap_ref, crewA, crewB)` | Post-commit fan-out: invalidates MQ1/MQ2 caches and sends SMS/Email to swapped crew. |

---

## 4. Design Patterns Linked to Legal to Fly

The platform applies **5 targeted design patterns** (**2 architectural** and **3 object-oriented**), each solving a concrete problem from our airline rostering domain.

### 4.1 Architectural Patterns

1. **Database per Service + Publish–Subscribe with Transactional Outbox**
   - **Story Problem Solved:** Mid-month disruptions (`R08` sick call `ABS-2026-001` for Crew 15, `R10` aircraft swap `B77W → A320`, or qualification revocation) must save the operational event immediately (**Save & Flag**) and reliably trigger assignment flagging in `rostering_db` and SMS alerts—without coupling databases or losing events if Kafka crashes right after a DB commit.
   - **Where Used:** `DisruptionSwapService`, `FlightScheduleService`, and `QualificationService` write domain rows and an `outbox_events` row in the same local PostgreSQL transaction; `OutboxRelayWorker` publishes to `KafkaEventBus`, consumed by `AssignmentFlaggingConsumer` in `Duty & Roster Execution Service`.

2. **API Gateway + Repository Pattern (with Redis Read-Through Decorator)**
   - **Story Problem Solved:** Three distinct client channels (Mobile, Ops Web, Admin Console) require centralized JWT/RBAC enforcement without duplicating security code across 5 services; meanwhile, domain services (`DutyRosterService`) must stay testable and decoupled from raw PostgreSQL queries (`01_schema.sql`, `03_queries.sql`) and error codes (`23505`, `23P01`).
   - **Where Used:** `ApiGatewayAuthFilter` at the system edge; `ILegAssignmentRepository` implemented by `PostgresLegAssignmentRepository` and wrapped by `CachedRosterRepository` inside `Duty & Roster Execution Service`.

![Architectural Design Patterns UML Class Diagrams](diagrams/bonus_patterns_arch_classes.svg)

### 4.2 Object-Oriented Patterns

3. **Strategy Pattern (`IRestPolicyStrategy`)**
   - **Story Problem Solved:** Minimum rest rules vary by operational policy and regulatory updates—currently `12h00m` (`43,200 s`) baseline (`R02`, `Q2`), while international/long-haul sectors crossing 4+ time zones require `14h–24h` (`CR-3`). Hardcoding `12.0` inside the roster validator forces risky core rewrites whenever aviation authority rules change.
   - **Where Used:** `RestComplianceEvaluator` inside `Duty & Roster Execution Service` delegates gap evaluation to swappable strategies (`Standard12hRestStrategy` for baseline `R02`; `IntlLongHaulRestStrategy` using `airports.timezone_name` for `CR-3`).

4. **State Pattern (`ISwapState`)**
   - **Story Problem Solved:** Under `R09`, `roster_swaps` follow strict legal transitions (`PENDING → APPROVED | REJECTED | CANCELLED`), and once `APPROVED`, the swap and its `swap_items` become **immutable audit records** (cannot be downgraded, edited, or deleted—verified by `T23c–e`). Scattering `if (status == ...)` branches across handlers invites illegal state-downgrade bugs.
   - **Where Used:** `RosterSwap` aggregate inside `Disruption & Roster Swap Service`, delegating `approve()`, `reject()`, `cancel()`, and `modifyOrDeleteItem()` to `PendingState`, `ApprovedState` (throws `ImmutableSwapException`), and `RejectedCancelledState`.

5. **Observer Pattern (`IDisruptionObserver`)**
   - **Story Problem Solved:** When a disruption event arrives (`AbsenceReported`, `LegAircraftSubstituted`, `QualificationRevoked`), multiple independent reactions must execute without bloating a monolithic handler: (a) flag future `ACTIVE` assignments as `FLAGGED` while preserving `COMPLETED` work (`R08`/`R10`), (b) evict stale Redis `MQ1`/`MQ2` keys, and (c) notify Operations Control (`EQ9`) and affected crew via SMS/Email.
   - **Where Used:** `DisruptionEventDispatcher` inside `Duty & Roster Execution Service` notifies concrete observers `AssignmentFlagger`, `CacheInvalidator`, and `CrewNotifier`.

![Object-Oriented Design Patterns UML Class Diagrams](diagrams/bonus_patterns_oo_classes.svg)

---

## 5. Critical Flow (Idea #3): Crew Swap Approval & Failure Handling

**Assigned Critical Flow (Idea #3):** *"Swap two crew members on a flight and check the rest and qualification rules."*

### 5.1 End-to-End Sequence Diagram (Request → Saved Data + Failure Path)

![Critical Flow Sequence Diagram — Crew Swap Approval](diagrams/bonus_swap_critical_flow_sequence.svg)

### 5.2 What Happens If a Service in the Flow Is Down?

Because aviation crew legality is safety-critical, the swap workflow enforces **strict fail-closed validation** before mutation and **Saga compensation** for post-mutation partial failures:

| Failed Component | Exact Point of Failure | System Behavior & Recovery Mechanism | Database State Guarantee |
|---|---|---|---|
| **Qualification Service** (or Crew Directory / Flight Schedule) **DOWN** | Step 4–6 (pre-commit validation) | gRPC deadline (`2 s`) expires and the **Circuit Breaker** opens. **Fail-Closed Policy:** the system *never* falls back to stale cache or approves unverified credentials. Returns `HTTP 503 Service Unavailable` (`QUAL_SERVICE_UNAVAILABLE`) with `Retry-After`. | **Zero mutations:** `roster_swaps` remains `PENDING`; `leg_assignments` untouched (`v1` stays `ACTIVE`). |
| **Duty & Roster Service** **DOWN** before commit | Step 7 (rest check & assignment write) | gRPC call fails fast; Swap Service aborts approval and notifies Operations Controller that rest/roster verification is temporarily unavailable. | **Zero mutations:** both `rostering_db` and `disruption_db` remain completely consistent (`PENDING`). |
| **Disruption & Swap Service crashes** *after* Step 9 committed `v2` in `rostering_db` | Between Step 9 and Step 10 (partial Saga failure) | Swap Service acts as a **Saga Orchestrator** keyed by `swap_ref` (idempotency key). On restart or controller retry with the same `Idempotency-Key`, it queries `rostering_db` by `swap_ref`: either completes Step 10 (`APPROVED`) idempotently, or—if aborted—emits `CompensateSwapAssignment` via Outbox to mark `v2 = CANCELLED` and restore `v1 = ACTIVE`. | **Eventual consistency with full audit lineage:** no orphaned `SUPERSEDED` seats or silent double-assignments. |
| **Kafka Broker or Twilio/SendGrid DOWN** | Step 13–14 (post-commit async fan-out) | Swap approval **still succeeds (`200 OK`)** because both PostgreSQL commits completed. `outbox_events` retains `SwapApproved` until Kafka recovers (at-least-once delivery), and Notification Worker uses exponential retry + Dead-Letter Queue (DLQ). | **100% durable:** core compliance state in PostgreSQL is unaffected by messaging outages. |

---

## 6. Security, User Roles & Enforcement Layers

The user roles map directly to the 5 aviation stakeholders modeled in `requirements_analysis.md` (`use_case_diagram.svg`):

| User Role | Read Access (Can See) | Write / Action Permissions (Can Do) | Explicitly Forbidden |
|---|---|---|---|
| **`CREW_MEMBER`** | Own published duties, own leg assignments, own qualifications (`crew_member_id == jwt.crew_id`), open swap requests involving self. | Submit `PENDING` swap requests (`swap_items`), report own absences (`SICK`/`VACATION`), upload own sick note PDF to S3. | View other crew's medicals/absences; approve swaps; edit schedules or qualifications. |
| **`ROSTER_PLANNER`** | All flights, legs, required positions, duties, assignments, active crew eligibility (`MQ1`, `MQ2`, `EQ4`, `EQ7`, `EQ8`). | Create/edit `DRAFT` flights/legs, `required_positions`, `duty_periods`, `leg_assignments`; publish rosters. | Approve mid-month swaps; revoke/issue credentials; delete historical `COMPLETED` duties. |
| **`OPS_CONTROLLER`** | Full live operational roster, `FLAGGED` exception queue (`EQ9`), sick-call replacement candidates (`EQ5`), swap queues. | Approve/reject `roster_swaps` (`R09`), confirm sick-call replacements, retime legs & substitute aircraft (`R10`). | Delete or downgrade `APPROVED` swaps (`R09` trigger); alter crew qualifications. |
| **`QUAL_ADMIN`** | All `qualification_types`, `crew_qualifications`, 30-day expiry alerts (`MQ3`), uploaded license/medical PDFs. | Issue, renew (`Q9`), suspend, or revoke (`R10`) crew qualifications; manage S3 certificate uploads. | Create/modify flight legs, duty periods, leg assignments, or roster swaps. |
| **`COMPLIANCE_OFFICER`** | **Full Read-Only** across all 17 tables, `SUPERSEDED`/`REVOKED`/`CANCELLED` history, `EQ4`–`EQ9` audits, immutable access logs. | Export regulatory compliance reports and audit trails (ECAA/GCAA inspection packets). | **Zero write/update/delete** privileges on any operational table. |

**Where Security Is Enforced (3-Tier Defense-in-Depth):**
1. **Edge Layer (API Gateway + Keycloak OIDC):** Terminates TLS 1.3, validates RS256 JWT signature/expiry via cached JWKS, and enforces route-level RBAC (e.g., `POST /swaps/{id}/approve` permits only `OPS_CONTROLLER`; `POST /qualifications/*` permits only `QUAL_ADMIN`).
2. **Service Layer (ABAC Ownership + Internal mTLS):** Services verify resource-level ownership (e.g., `Crew Directory` and `Disruption Service` enforce `req.crew_id == jwt.crew_id` for `CREW_MEMBER`), authenticate all internal service-to-service gRPC calls via **mutual TLS (mTLS)**, and issue short-lived (5-minute) pre-signed S3 URLs for medical PDFs.
3. **Database Layer (Least-Privilege PG Roles + Immutable Triggers):** Each microservice authenticates to *only* its own PostgreSQL database with a dedicated role (`rostering_svc_role`, `swap_svc_role`, etc.; `compliance_ro_role` has `SELECT`-only). Physical `ON DELETE RESTRICT` FKs and `R09` triggers (`trg_roster_swaps_approval_check`, `trg_swap_items_integrity`) prevent tampering even if an application instance is compromised.

---

## 7. Core Model Traceability, Oral Defense Q&A & References

### 7.1 End-to-End Traceability (Services ↔ 3NF Schema ↔ Business Rules ↔ Queries)

| Service | Owned 3NF Tables | Core Rules Enforced | Primary Queries Supported |
|---|---|---|---|
| Crew Directory & Eligibility | `ranks`, `bases`, `crew_positions`, `rank_position_eligibilities`, `crew_members` | `R01`, `R05` (rank matrix), `R07` (home base ref) | `MQ1`, `EQ5`, `EQ7`, `EQ8` |
| Qualification & Licensing | `qualification_types`, `crew_qualifications` | `R01`, `R04` (full-leg validity), `R10` (revocation) | `MQ1`, `MQ3` (30d expiry), `EQ5` |
| Flight Schedule & Staffing | `airports`, `aircraft_types`, `flights`, `flight_legs`, `required_positions` | `R01`, `R05` (`min_count`), `R10` (retiming/swap) | `MQ1`, `MQ2`, `MQ3`, `EQ7` |
| Duty & Roster Execution | `duty_periods`, `leg_assignments` | `R02` (GiST + 12h rest), `R03`, `R05`, `R06`, `R08`/`R10` flag | `MQ1`, `MQ2`, `EQ4`, `EQ7`, `EQ8`, `EQ9` |
| Disruption & Roster Swap | `absences`, `roster_swaps`, `swap_items` | `R08` (Save & Flag), `R09` (immutable swap lineage) | `EQ5`, `EQ6` (recursive chains), `EQ9` |

### 7.2 Oral Defense Quick-Reference Q&A (Every Member Can Explain Any Part)

1. **Q: Why split into 5 services instead of 17 (one per table) or 1 monolith?**  
   *A:* One service per table creates distributed chatty joins and breaks transactional invariants (e.g., `roster_swaps` + `swap_items` must commit together; `flight_legs` + `required_positions` belong together). Grouping by bounded airline business areas keeps strong ACID transactions inside each service (`5+2+5+2+3 = 17` tables) while allowing independent scaling of read-heavy flight/roster queries vs. compliance workflows.
2. **Q: Why does `MQ1` use BOTH cached data (Crew Directory) and live sync gRPC (Qualification & Absence)?**  
   *A:* Ranks and home bases change rarely, so async Redis replication avoids N+1 calls. Conversely, a revoked type rating or a sick call reported 30 seconds ago is safety-critical—live batched gRPC guarantees we never suggest an illegal replacement.
3. **Q: How do you enforce cross-service foreign keys like `crew_qualifications.crew_member_id` without shared DBs?**  
   *A:* Each service stores the validated logical ID (`crew_member_id`) verified via sync gRPC/cached reference at write time; `Crew Directory` uses soft retirement (`is_active = FALSE`) rather than hard `DELETE`, preserving referential lineage across services.
4. **Q: Why Fail-Closed when Qualification Service is down during a swap instead of falling back to cache?**  
   *A:* In aviation compliance, approving a crew swap with an expired or revoked Class 1 Medical or Type Rating is a legal violation. Keeping the swap `PENDING` and returning `HTTP 503` preserves safety and database integrity.
5. **Q: How does the Strategy Pattern help with the Surprise Change Requests (`CR-1`..`CR-5`)?**  
   *A:* Adding international 14h–24h rest rules (`CR-3`) only requires plugging in `IntlLongHaulRestStrategy` implementing `IRestPolicyStrategy`—no edits to `RestComplianceEvaluator` or the GiST overlap constraint.
6. **Q: Where is `CREW_MEMBER` prevented from viewing another pilot's medical certificate?**  
   *A:* Two layers: the API Gateway validates the signed Keycloak JWT and role claim, and `Qualification Service` enforces ABAC (`target_crew_id == jwt.crew_id` unless role is `QUAL_ADMIN` or `COMPLIANCE_OFFICER`) before issuing any S3 pre-signed URL.

### 7.3 Tools, Standards & References Cited (Core Rule #3 Attribution)

- **Core Database & Artifacts:** `airline-roster-db/sql/01_schema.sql`, `02_seed_data.sql`, `03_queries.sql`, `docs/requirements_analysis.md`, `docs/logical_relational_schema.md`, and `docs/solution_document.pdf`.
- **Technologies & Standards Referenced:** PostgreSQL 15+ Official Documentation (`btree_gist`, exclusion constraints, `TIMESTAMPTZ`, transactional isolation); UML 2.5 Superstructure Specification (Class & Sequence diagrams); Richardson, C. *Microservices Patterns* (Database per Service, Transactional Outbox, Saga Orchestration); Gamma et al. *Design Patterns* (Strategy, State, Observer); OAuth 2.0 / OpenID Connect (OIDC) & RBAC security standards.

-- ============================================================================
-- IDEA 3: LEGAL TO FLY — AIRLINE CREW ROSTERING DATABASE
-- File: sql/03_queries.sql
-- Author: Youssef Eid Helal (ID: 931250648) — SQL Query Engineering & Compliance Validation Lead
-- Target RDBMS: PostgreSQL 15+
-- Execution: psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/sql/03_queries.sql
--
-- Deterministic audit anchor:
--   The dataset is frozen at the roster planning date 2026-12-12 ("as_of_date").
--   Every time-relative query below takes as_of_date from an inline params CTE
--   so that repeated executions return identical results. Change the single date
--   literal in the params CTE (or leg_id / aircraft_code in Q1) to re-run the
--   compliance checks for another day, aircraft, or flight leg.
--
-- Query inventory (3 mandatory + 6 extended = 9 compliance queries):
--   MQ1  Qualified & rested replacement candidates for aircraft A before leg L  (R02, R04, R05)
--   MQ2  Understaffed flight legs with missing required positions               (R05)
--   MQ3  30-day qualification expiry alert with assignments past expiry         (R04)
--   EQ4  Monthly cumulative duty-hour violations                                (R03)
--   EQ5  Valid replacement candidates for sick-call absences                    (R02, R04, R05, R08)
--   EQ6  Roster swap audit history with chained-swap depth                      (R09, R10)
--   EQ7  Home-base departure and return compliance audit                        (R07)
--   EQ8  Crew utilization by rank (hours, duties, legs, ranking)               (R03)
--   EQ9  Flagged assignment exception queue with overlapping absence evidence   (R08, R10)
-- ============================================================================


-- ============================================================================
-- MQ1 — CREW QUALIFIED FOR AIRCRAFT A WITH >= 12 HOURS REST BEFORE LEG L
-- ----------------------------------------------------------------------------
-- Scenario: leg 3 (LHR -> JFK, B77W, 2026-12-13 10:00 UTC) is missing a First
-- Officer. Return active crew members who:
--   1. Hold an ACTIVE aircraft type rating for B77W covering the full leg
--      [issue_date <= dep UTC date, expiry_date >= arr UTC date] (R04),
--   2. Hold an ACTIVE medical certificate covering the full leg (R04),
--   3. Have an eligible rank for an open required position on the leg (R05),
--   4. Have NO overlapping absence for the leg window (R08),
--   5. Are NOT already ACTIVE on the same leg (R05 unique crew/leg),
--   6. Have at least 12 hours from their last prior duty release to the leg's
--      scheduled departure, or have no prior duty (R02).
-- Relational algebra sketch:
--   pi[...] ( sigma[open_slot] (RP anti-join filled)
--             join RPE join CM
--             semijoin TR(active, covers leg, aircraft) semijoin MED(active, covers leg)
--             anti-join ABS(overlap) anti-join existing LA(ACTIVE on leg)
--             anti-join prior-duty(release > sched_dep - 12h) )
-- ============================================================================
WITH params AS (
    SELECT
        3::INTEGER     AS target_leg_id,
        'B77W'::TEXT   AS aircraft_code,
        12.0::NUMERIC  AS min_rest_hours
),
leg AS (
    SELECT
        fl.flight_leg_id,
        f.carrier_code || ' ' || f.flight_no AS flight_no,
        fl.leg_seq,
        at.type_code AS aircraft_code,
        dep.airport_code AS dep_airport,
        arr.airport_code AS arr_airport,
        fl.sched_dep_ts,
        fl.sched_arr_ts,
        fl.leg_status,
        (fl.sched_dep_ts AT TIME ZONE 'UTC')::DATE AS dep_date_utc,
        (fl.sched_arr_ts AT TIME ZONE 'UTC')::DATE AS arr_date_utc
    FROM params AS p
    JOIN flight_legs AS fl
      ON fl.flight_leg_id = p.target_leg_id
    JOIN flights AS f
      ON f.flight_id = fl.flight_id
    JOIN aircraft_types AS at
      ON at.aircraft_type_id = fl.aircraft_type_id
    JOIN airports AS dep
      ON dep.airport_id = fl.dep_airport_id
    JOIN airports AS arr
      ON arr.airport_id = fl.arr_airport_id
),
-- Required positions on leg L that still have at least one open slot
open_slots AS (
    SELECT
        rp.required_position_id,
        rp.crew_position_id,
        cp.position_code,
        cp.position_name,
        cp.requires_type_rating,
        rp.min_count,
        COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') AS filled_active,
        rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') AS open_count
    FROM leg AS l
    JOIN required_positions AS rp
      ON rp.flight_leg_id = l.flight_leg_id
    JOIN crew_positions AS cp
      ON cp.crew_position_id = rp.crew_position_id
    LEFT JOIN leg_assignments AS la
      ON la.required_position_id = rp.required_position_id
    GROUP BY rp.required_position_id, rp.crew_position_id, cp.position_code,
             cp.position_name, cp.requires_type_rating, rp.min_count
    HAVING rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') > 0
),
-- Last release time of each crew member's most recent prior active/completed duty
last_duty AS (
    SELECT
        dp.crew_member_id,
        MAX(dp.release_ts) AS last_release_ts
    FROM duty_periods AS dp
    JOIN leg AS l
      ON dp.release_ts <= l.sched_dep_ts
    WHERE dp.status IN ('ACTIVE', 'COMPLETED')
    GROUP BY dp.crew_member_id
)
SELECT
    l.flight_leg_id                              AS leg_id,
    l.flight_no,
    l.leg_seq,
    l.aircraft_code,
    l.dep_airport || ' -> ' || l.arr_airport     AS route,
    l.sched_dep_ts AT TIME ZONE 'UTC'            AS sched_dep_utc,
    o.position_code                              AS open_position,
    r.rank_code,
    cm.crew_member_id,
    cm.employee_no,
    cm.full_name,
    hb.base_code                                 AS home_base,
    ld.last_release_ts AT TIME ZONE 'UTC'        AS last_duty_release_utc,
    ROUND(
        EXTRACT(EPOCH FROM (l.sched_dep_ts - ld.last_release_ts))::NUMERIC / 3600.0,
        2
    )                                            AS rest_hours_before_leg,
    tr.expiry_date                               AS type_rating_expiry,
    med.expiry_date                              AS medical_expiry
FROM params AS p
CROSS JOIN leg AS l
JOIN open_slots AS o
  ON TRUE
JOIN rank_position_eligibilities AS rpe
  ON rpe.crew_position_id = o.crew_position_id
JOIN crew_members AS cm
  ON cm.rank_id = rpe.rank_id
 AND cm.is_active = TRUE
JOIN ranks AS r
  ON r.rank_id = cm.rank_id
JOIN bases AS hb
  ON hb.base_id = cm.home_base_id
LEFT JOIN last_duty AS ld
  ON ld.crew_member_id = cm.crew_member_id
-- R04: active aircraft type rating for aircraft A covering the full leg
LEFT JOIN LATERAL (
    SELECT cq.expiry_date
    FROM crew_qualifications AS cq
    JOIN qualification_types AS qt
      ON qt.qualification_type_id = cq.qualification_type_id
    JOIN aircraft_types AS at
      ON at.aircraft_type_id = qt.aircraft_type_id
    WHERE cq.crew_member_id = cm.crew_member_id
      AND cq.status = 'ACTIVE'
      AND qt.qual_category = 'TYPE_RATING'
      AND at.type_code = p.aircraft_code
      AND cq.issue_date <= l.dep_date_utc
      AND cq.expiry_date >= l.arr_date_utc
    ORDER BY cq.expiry_date DESC
    LIMIT 1
) AS tr ON TRUE
-- R04: active medical certificate covering the full leg
LEFT JOIN LATERAL (
    SELECT cq.expiry_date
    FROM crew_qualifications AS cq
    JOIN qualification_types AS qt
      ON qt.qualification_type_id = cq.qualification_type_id
    WHERE cq.crew_member_id = cm.crew_member_id
      AND cq.status = 'ACTIVE'
      AND qt.qual_category = 'MEDICAL'
      AND cq.issue_date <= l.dep_date_utc
      AND cq.expiry_date >= l.arr_date_utc
    ORDER BY cq.expiry_date DESC
    LIMIT 1
) AS med ON TRUE
WHERE
    -- R04: type rating required for pilot seats; medical required for every seat
    (o.requires_type_rating = FALSE OR tr.expiry_date IS NOT NULL)
    AND med.expiry_date IS NOT NULL
    -- R02: at least 12 hours rest since last prior duty release (or no prior duty)
    AND (
        ld.last_release_ts IS NULL
        OR l.sched_dep_ts - ld.last_release_ts >= (p.min_rest_hours * INTERVAL '1 hour')
    )
    -- R05/availability: no duty overlapping the leg window
    AND NOT EXISTS (
        SELECT 1
        FROM duty_periods AS dp
        WHERE dp.crew_member_id = cm.crew_member_id
          AND dp.status IN ('ACTIVE', 'COMPLETED')
          AND tstzrange(dp.report_ts, dp.release_ts, '[)')
              && tstzrange(l.sched_dep_ts, l.sched_arr_ts, '[)')
    )
    -- R08: no absence overlapping the leg window
    AND NOT EXISTS (
        SELECT 1
        FROM absences AS a
        WHERE a.crew_member_id = cm.crew_member_id
          AND tstzrange(a.start_ts, a.end_ts, '[)')
              && tstzrange(l.sched_dep_ts, l.sched_arr_ts, '[)')
    )
    -- R05: not already holding an ACTIVE placement on the leg
    AND NOT EXISTS (
        SELECT 1
        FROM leg_assignments AS la
        JOIN duty_periods AS dp
          ON dp.duty_period_id = la.duty_period_id
        JOIN required_positions AS rp
          ON rp.required_position_id = la.required_position_id
        WHERE dp.crew_member_id = cm.crew_member_id
          AND rp.flight_leg_id = l.flight_leg_id
          AND la.status = 'ACTIVE'
    )
ORDER BY o.position_code, rest_hours_before_leg DESC NULLS LAST, cm.crew_member_id;


-- ============================================================================
-- MQ2 — FLIGHT LEGS WITH MISSING REQUIRED POSITIONS
-- ----------------------------------------------------------------------------
-- Counts only ACTIVE placements per (leg, position) and compares with
-- required_positions.min_count. FLAGGED (sick-call), SUPERSEDED (swapped-out)
-- and CANCELLED placements do NOT count toward staffing. CANCELLED and
-- COMPLETED legs are excluded from the action queue.
-- ============================================================================
SELECT
    fl.flight_leg_id                                  AS leg_id,
    fl.leg_seq,
    f.carrier_code || ' ' || f.flight_no              AS flight_no,
    dep.airport_code || ' -> ' || arr.airport_code    AS route,
    fl.sched_dep_ts AT TIME ZONE 'UTC'                AS sched_dep_utc,
    fl.leg_status,
    cp.position_code,
    cp.position_name,
    rp.min_count,
    COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') AS filled_active,
    rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') AS missing_count,
    ARRAY_AGG(
        cm.full_name ORDER BY la.leg_assignment_id
    ) FILTER (WHERE la.status = 'ACTIVE')             AS active_assigned_crew
FROM flight_legs AS fl
JOIN flights AS f
  ON f.flight_id = fl.flight_id
JOIN airports AS dep
  ON dep.airport_id = fl.dep_airport_id
JOIN airports AS arr
  ON arr.airport_id = fl.arr_airport_id
JOIN required_positions AS rp
  ON rp.flight_leg_id = fl.flight_leg_id
JOIN crew_positions AS cp
  ON cp.crew_position_id = rp.crew_position_id
LEFT JOIN leg_assignments AS la
  ON la.required_position_id = rp.required_position_id
LEFT JOIN duty_periods AS dp
  ON dp.duty_period_id = la.duty_period_id
LEFT JOIN crew_members AS cm
  ON cm.crew_member_id = dp.crew_member_id
WHERE fl.leg_status IN ('DRAFT', 'PUBLISHED', 'DEPARTED', 'DELAYED')
GROUP BY
    fl.flight_leg_id, fl.leg_seq, f.carrier_code, f.flight_no,
    dep.airport_code, arr.airport_code, fl.sched_dep_ts, fl.leg_status,
    cp.position_code, cp.position_name, rp.min_count
HAVING rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') > 0
ORDER BY fl.sched_dep_ts, fl.flight_leg_id, cp.position_code;


-- ============================================================================
-- MQ3 — CREW WHOSE QUALIFICATION EXPIRES WITHIN 30 DAYS AND WHO ARE ASSIGNED
--       AFTER THAT EXPIRY DATE
-- ----------------------------------------------------------------------------
-- Anchor: as_of_date = 2026-12-12 (roster freeze). Window: (as_of, as_of + 30].
-- A qualification is flagged when its ACTIVE record expires inside the alert
-- window AND the same crew member holds a live assignment (ACTIVE, FLAGGED or
-- COMPLETED; swapped-out/superseded and cancelled versions are excluded) on a
-- flight leg whose scheduled UTC departure date is AFTER the expiry date.
-- ============================================================================
WITH params AS (
    SELECT DATE '2026-12-12'::DATE AS as_of_date, 30 AS alert_days
),
expiring AS (
    SELECT
        cq.crew_member_id,
        cq.crew_qualification_id,
        cq.qualification_type_id,
        qt.qual_code,
        qt.qual_name,
        qt.qual_category,
        cq.issuer,
        cq.issuance_ref,
        cq.expiry_date,
        cq.expiry_date - p.as_of_date AS days_until_expiry
    FROM params AS p
    JOIN crew_qualifications AS cq
      ON cq.status = 'ACTIVE'
    JOIN qualification_types AS qt
      ON qt.qualification_type_id = cq.qualification_type_id
    WHERE cq.expiry_date > p.as_of_date
      AND cq.expiry_date <= p.as_of_date + p.alert_days
),
assigned_after AS (
    SELECT
        dp.crew_member_id,
        fl.flight_leg_id,
        fl.flight_id,
        fl.leg_seq,
        dep.airport_code || ' -> ' || arr.airport_code AS route,
        fl.sched_dep_ts,
        fl.sched_arr_ts,
        fl.leg_status,
        la.leg_assignment_id,
        la.status AS assignment_status,
        cp.position_code
    FROM leg_assignments AS la
    JOIN duty_periods AS dp
      ON dp.duty_period_id = la.duty_period_id
    JOIN required_positions AS rp
      ON rp.required_position_id = la.required_position_id
    JOIN crew_positions AS cp
      ON cp.crew_position_id = rp.crew_position_id
    JOIN flight_legs AS fl
      ON fl.flight_leg_id = rp.flight_leg_id
    JOIN airports AS dep
      ON dep.airport_id = fl.dep_airport_id
    JOIN airports AS arr
      ON arr.airport_id = fl.arr_airport_id
    WHERE la.status IN ('ACTIVE', 'FLAGGED', 'COMPLETED')
      AND fl.leg_status <> 'CANCELLED'
)
SELECT
    cm.crew_member_id,
    cm.employee_no,
    cm.full_name,
    r.rank_code,
    e.qual_code,
    e.qual_name,
    e.qual_category,
    e.issuer,
    e.issuance_ref,
    e.expiry_date,
    e.days_until_expiry,
    aa.flight_leg_id                                   AS assigned_leg_id,
    f.carrier_code || ' ' || f.flight_no               AS flight_no,
    aa.leg_seq,
    aa.route,
    aa.sched_dep_ts AT TIME ZONE 'UTC'                 AS sched_dep_utc,
    (aa.sched_dep_ts AT TIME ZONE 'UTC')::DATE - e.expiry_date AS days_past_expiry,
    aa.position_code,
    aa.assignment_status
FROM expiring AS e
JOIN assigned_after AS aa
  ON aa.crew_member_id = e.crew_member_id
 AND (aa.sched_arr_ts AT TIME ZONE 'UTC')::DATE > e.expiry_date
JOIN crew_members AS cm
  ON cm.crew_member_id = e.crew_member_id
JOIN ranks AS r
  ON r.rank_id = cm.rank_id
JOIN flights AS f
  ON f.flight_id = aa.flight_id
WHERE NOT EXISTS (
    -- Q9: Do not alert when an overlapping ACTIVE renewal of the same type already covers the leg
    SELECT 1
    FROM crew_qualifications AS ren
    WHERE ren.crew_member_id = e.crew_member_id
      AND ren.qualification_type_id = e.qualification_type_id
      AND ren.crew_qualification_id <> e.crew_qualification_id
      AND ren.status = 'ACTIVE'
      AND ren.issue_date <= (aa.sched_dep_ts AT TIME ZONE 'UTC')::DATE
      AND ren.expiry_date >= (aa.sched_arr_ts AT TIME ZONE 'UTC')::DATE
)
ORDER BY e.expiry_date, cm.crew_member_id, aa.sched_dep_ts;


-- ============================================================================
-- EQ4 — MONTHLY CUMULATIVE DUTY-HOUR VIOLATIONS (R03)
-- ----------------------------------------------------------------------------
-- Policy assumption (pending client confirmation in Q3): a crew member may work
-- at most 100.00 duty hours in one calendar month (UTC). Duty hours are the
-- elapsed time from report_ts to release_ts of ACTIVE/COMPLETED duties.
-- ============================================================================
WITH params AS (
    SELECT
        DATE '2026-12-01'::DATE AS window_start,
        DATE '2026-12-31'::DATE AS window_end,
        100.0::NUMERIC          AS monthly_cap_hours
),
monthly AS (
    SELECT
        dp.crew_member_id,
        DATE_TRUNC('month', dp.report_ts AT TIME ZONE 'UTC')::DATE AS duty_month,
        COUNT(*) AS duty_count,
        SUM(EXTRACT(EPOCH FROM (dp.release_ts - dp.report_ts))::NUMERIC / 3600.0) AS total_duty_hours
    FROM duty_periods AS dp
    CROSS JOIN params AS p
    WHERE dp.status IN ('ACTIVE', 'COMPLETED')
      AND (dp.report_ts AT TIME ZONE 'UTC')::DATE BETWEEN p.window_start AND p.window_end
    GROUP BY dp.crew_member_id, DATE_TRUNC('month', dp.report_ts AT TIME ZONE 'UTC')::DATE
)
SELECT
    cm.crew_member_id,
    cm.employee_no,
    cm.full_name,
    r.rank_code,
    m.duty_month,
    m.duty_count,
    ROUND(m.total_duty_hours, 2)                          AS total_duty_hours,
    p.monthly_cap_hours                                   AS policy_cap_hours,
    ROUND(m.total_duty_hours - p.monthly_cap_hours, 2)    AS excess_hours,
    'VIOLATION'::TEXT                                     AS compliance_status
FROM monthly AS m
CROSS JOIN params AS p
JOIN crew_members AS cm
  ON cm.crew_member_id = m.crew_member_id
JOIN ranks AS r
  ON r.rank_id = cm.rank_id
WHERE m.total_duty_hours > p.monthly_cap_hours
ORDER BY m.duty_month, total_duty_hours DESC;


-- ============================================================================
-- EQ5 — VALID REPLACEMENT CANDIDATES FOR SICK-CALL ABSENCES (R08 -> R02/R04/R05)
-- ----------------------------------------------------------------------------
-- Step 1: locate SICK absences and the crew member's own FLAGGED assignment
--         whose leg overlaps the absence interval (auto-flagged by trigger
--         trg_absences_flag_future_assignments).
-- Step 2: treat that assignment's required position (leg + position) as the
--         vacancy to fill.
-- Step 3: find active crew members who are NOT absent in the leg window, hold
--         an eligible rank for the position, cover the leg with a valid type
--         rating (when the position requires one) and a valid medical, are not
--         already ACTIVE on the leg, have no overlapping duty, and have at least
--         12 hours rest from their last prior duty release to the leg departure.
-- ============================================================================
WITH params AS (
    SELECT 12.0::NUMERIC AS min_rest_hours
),
vacancies AS (
    SELECT
        a.absence_id,
        a.report_ref,
        a.start_ts AS absence_start,
        a.end_ts   AS absence_end,
        absent_cm.crew_member_id AS absent_crew_id,
        absent_cm.full_name      AS absent_crew_name,
        la.leg_assignment_id     AS flagged_assignment_id,
        rp.required_position_id,
        rp.crew_position_id,
        cp.position_code,
        cp.requires_type_rating,
        fl.flight_leg_id,
        f.carrier_code || ' ' || f.flight_no AS flight_no,
        fl.leg_seq,
        dep.airport_code || ' -> ' || arr.airport_code AS route,
        fl.sched_dep_ts,
        fl.sched_arr_ts,
        (fl.sched_dep_ts AT TIME ZONE 'UTC')::DATE AS dep_date_utc,
        (fl.sched_arr_ts AT TIME ZONE 'UTC')::DATE AS arr_date_utc,
        at.type_code AS aircraft_code
    FROM absences AS a
    JOIN crew_members AS absent_cm
      ON absent_cm.crew_member_id = a.crew_member_id
    JOIN leg_assignments AS la
      ON la.status = 'FLAGGED'
    JOIN duty_periods AS dp
      ON dp.duty_period_id = la.duty_period_id
     AND dp.crew_member_id = a.crew_member_id
    JOIN required_positions AS rp
      ON rp.required_position_id = la.required_position_id
    JOIN crew_positions AS cp
      ON cp.crew_position_id = rp.crew_position_id
    JOIN flight_legs AS fl
      ON fl.flight_leg_id = rp.flight_leg_id
    JOIN flights AS f
      ON f.flight_id = fl.flight_id
    JOIN airports AS dep
      ON dep.airport_id = fl.dep_airport_id
    JOIN airports AS arr
      ON arr.airport_id = fl.arr_airport_id
    JOIN aircraft_types AS at
      ON at.aircraft_type_id = fl.aircraft_type_id
    WHERE a.absence_type = 'SICK'
      AND tstzrange(a.start_ts, a.end_ts, '[)')
          && tstzrange(fl.sched_dep_ts, fl.sched_arr_ts, '[)')
            )
SELECT
    v.report_ref,
    v.absent_crew_name,
    v.flagged_assignment_id,
    v.flight_leg_id                              AS leg_id,
    v.flight_no,
    v.route,
    v.sched_dep_ts AT TIME ZONE 'UTC'            AS sched_dep_utc,
    v.aircraft_code,
    v.position_code                              AS vacant_position,
    cand.crew_member_id                          AS candidate_crew_id,
    cand.employee_no,
    cand.full_name                               AS candidate_name,
    r.rank_code,
    hb.base_code                                 AS home_base,
    ld.last_release_ts AT TIME ZONE 'UTC'        AS last_duty_release_utc,
    ROUND(
        EXTRACT(EPOCH FROM (v.sched_dep_ts - ld.last_release_ts))::NUMERIC / 3600.0,
        2
    )                                            AS rest_hours_before_leg,
    tr.expiry_date                               AS type_rating_expiry,
    med.expiry_date                              AS medical_expiry,
    'ELIGIBLE'::TEXT                             AS candidate_status
FROM vacancies AS v
CROSS JOIN params AS p
JOIN rank_position_eligibilities AS rpe
  ON rpe.crew_position_id = v.crew_position_id
JOIN crew_members AS cand
  ON cand.rank_id = rpe.rank_id
 AND cand.is_active = TRUE
 AND cand.crew_member_id <> v.absent_crew_id
JOIN ranks AS r
  ON r.rank_id = cand.rank_id
JOIN bases AS hb
  ON hb.base_id = cand.home_base_id
LEFT JOIN LATERAL (
    SELECT MAX(dp.release_ts) AS last_release_ts
    FROM duty_periods AS dp
    WHERE dp.crew_member_id = cand.crew_member_id
      AND dp.status IN ('ACTIVE', 'COMPLETED')
      AND dp.release_ts <= v.sched_dep_ts
) AS ld ON TRUE
LEFT JOIN LATERAL (
    SELECT cq.expiry_date
    FROM crew_qualifications AS cq
    JOIN qualification_types AS qt
      ON qt.qualification_type_id = cq.qualification_type_id
    JOIN aircraft_types AS at
      ON at.aircraft_type_id = qt.aircraft_type_id
    WHERE cq.crew_member_id = cand.crew_member_id
      AND cq.status = 'ACTIVE'
      AND qt.qual_category = 'TYPE_RATING'
      AND at.type_code = v.aircraft_code
      AND cq.issue_date <= v.dep_date_utc
      AND cq.expiry_date >= v.arr_date_utc
    ORDER BY cq.expiry_date DESC
    LIMIT 1
) AS tr ON TRUE
LEFT JOIN LATERAL (
    SELECT cq.expiry_date
    FROM crew_qualifications AS cq
    JOIN qualification_types AS qt
      ON qt.qualification_type_id = cq.qualification_type_id
    WHERE cq.crew_member_id = cand.crew_member_id
      AND cq.status = 'ACTIVE'
      AND qt.qual_category = 'MEDICAL'
      AND cq.issue_date <= v.dep_date_utc
      AND cq.expiry_date >= v.arr_date_utc
    ORDER BY cq.expiry_date DESC
    LIMIT 1
) AS med ON TRUE
WHERE
    -- R04: candidate covers the leg with valid credentials
    (v.requires_type_rating = FALSE OR tr.expiry_date IS NOT NULL)
    AND med.expiry_date IS NOT NULL
    -- R08: candidate has no overlapping absence in the leg window
    AND NOT EXISTS (
        SELECT 1
        FROM absences AS a
        WHERE a.crew_member_id = cand.crew_member_id
          AND tstzrange(a.start_ts, a.end_ts, '[)')
              && tstzrange(v.sched_dep_ts, v.sched_arr_ts, '[)')
    )
    -- R02: at least 12 hours rest from last prior duty release to leg departure
    AND (
        ld.last_release_ts IS NULL
        OR v.sched_dep_ts - ld.last_release_ts >= (p.min_rest_hours * INTERVAL '1 hour')
    )
    -- no duty overlapping the leg window
    AND NOT EXISTS (
        SELECT 1
        FROM duty_periods AS dp
        WHERE dp.crew_member_id = cand.crew_member_id
          AND dp.status IN ('ACTIVE', 'COMPLETED')
          AND tstzrange(dp.report_ts, dp.release_ts, '[)')
              && tstzrange(v.sched_dep_ts, v.sched_arr_ts, '[)')
    )
    -- R05: candidate is not already ACTIVE on this flight leg
    AND NOT EXISTS (
        SELECT 1
        FROM leg_assignments AS la
        JOIN duty_periods AS dp
          ON dp.duty_period_id = la.duty_period_id
        JOIN required_positions AS rp
          ON rp.required_position_id = la.required_position_id
        WHERE dp.crew_member_id = cand.crew_member_id
          AND rp.flight_leg_id = v.flight_leg_id
          AND la.status = 'ACTIVE'
    )
ORDER BY v.report_ref, rest_hours_before_leg DESC, cand.crew_member_id;


-- ============================================================================
-- EQ6 — ROSTER SWAP AUDIT HISTORY WITH CHAINED-SWAP DEPTH (R09)
-- ----------------------------------------------------------------------------
-- Recursive CTE walks the chain: a swap item whose outgoing assignment is not
-- itself the replacement of another item is a chain root (step 1). Each next
-- item starts from the previous item's replacement assignment, so a chained
-- transfer v1 -> v2 -> v3 appears as step 1 and step 2 while preserving the
-- superseded versions and their approval status (R09 audit trail).
-- ============================================================================
WITH RECURSIVE swap_chain AS (
    -- Anchor: chain roots (outgoing assignment was never produced by a swap)
    SELECT
        si.swap_item_id,
        si.roster_swap_id,
        si.outgoing_assignment_id,
        si.replacement_assignment_id,
        1 AS chain_step,
        ARRAY[si.outgoing_assignment_id] AS visited_assignments
    FROM swap_items AS si
    WHERE NOT EXISTS (
        SELECT 1
        FROM swap_items AS prev
        WHERE prev.replacement_assignment_id = si.outgoing_assignment_id
    )
    UNION ALL
    -- Recursive part: follow replacement -> next outgoing assignment (with cycle guard)
    SELECT
        si.swap_item_id,
        si.roster_swap_id,
        si.outgoing_assignment_id,
        si.replacement_assignment_id,
        sc.chain_step + 1,
        sc.visited_assignments || si.outgoing_assignment_id
    FROM swap_chain AS sc
    JOIN swap_items AS si
      ON si.outgoing_assignment_id = sc.replacement_assignment_id
    WHERE NOT (si.outgoing_assignment_id = ANY(sc.visited_assignments))
)
SELECT
    rs.swap_ref,
    rs.status                                  AS swap_status,
    rs.requested_ts AT TIME ZONE 'UTC'         AS requested_utc,
    sc.chain_step,
    fl.flight_leg_id                           AS leg_id,
    f.carrier_code || ' ' || f.flight_no       AS flight_no,
    dep.airport_code || ' -> ' || arr.airport_code AS route,
    cp.position_code,
    out_cm.employee_no                         AS outgoing_employee_no,
    out_cm.full_name                           AS outgoing_crew,
    out_la.assignment_version                  AS outgoing_version,
    out_la.status                              AS outgoing_assignment_status,
    rep_cm.employee_no                         AS replacement_employee_no,
    rep_cm.full_name                           AS replacement_crew,
    rep_la.assignment_version                  AS replacement_version,
    rep_la.status                              AS replacement_assignment_status
FROM swap_chain AS sc
JOIN roster_swaps AS rs
  ON rs.roster_swap_id = sc.roster_swap_id
JOIN leg_assignments AS out_la
  ON out_la.leg_assignment_id = sc.outgoing_assignment_id
JOIN duty_periods AS out_dp
  ON out_dp.duty_period_id = out_la.duty_period_id
JOIN crew_members AS out_cm
  ON out_cm.crew_member_id = out_dp.crew_member_id
JOIN required_positions AS rp
  ON rp.required_position_id = out_la.required_position_id
JOIN crew_positions AS cp
  ON cp.crew_position_id = rp.crew_position_id
JOIN flight_legs AS fl
  ON fl.flight_leg_id = rp.flight_leg_id
JOIN flights AS f
  ON f.flight_id = fl.flight_id
JOIN airports AS dep
  ON dep.airport_id = fl.dep_airport_id
JOIN airports AS arr
  ON arr.airport_id = fl.arr_airport_id
LEFT JOIN leg_assignments AS rep_la
  ON rep_la.leg_assignment_id = sc.replacement_assignment_id
LEFT JOIN duty_periods AS rep_dp
  ON rep_dp.duty_period_id = rep_la.duty_period_id
LEFT JOIN crew_members AS rep_cm
  ON rep_cm.crew_member_id = rep_dp.crew_member_id
ORDER BY rs.requested_ts, sc.chain_step, rs.swap_ref;


-- ============================================================================
-- EQ7 — HOME-BASE DEPARTURE AND RETURN COMPLIANCE AUDIT (R07)
-- ----------------------------------------------------------------------------
-- Per duty period, the first flown leg must depart from the crew member's home
-- base airport and the last flown leg must arrive at the home base airport.
-- Only duties with at least one live placement (ACTIVE/COMPLETED/FLAGGED) are
-- evaluated. Mismatches are classified as DEPARTURE_MISMATCH (first departure
-- differs), RETURN_MISMATCH (last arrival differs) or BOTH.
-- ============================================================================
WITH duty_legs AS (
    SELECT
        dp.duty_period_id,
        dp.crew_member_id,
        fl.flight_leg_id,
        f.carrier_code || ' ' || f.flight_no AS flight_no,
        fl.leg_seq,
        dep.airport_code AS dep_airport,
        arr.airport_code AS arr_airport,
        fl.sched_dep_ts,
        fl.sched_arr_ts,
        ROW_NUMBER() OVER (
            PARTITION BY dp.duty_period_id
            ORDER BY fl.sched_dep_ts ASC, fl.flight_leg_id ASC
        ) AS dep_order,
        ROW_NUMBER() OVER (
            PARTITION BY dp.duty_period_id
            ORDER BY fl.sched_arr_ts DESC, fl.flight_leg_id DESC
        ) AS arr_order
    FROM duty_periods AS dp
    JOIN leg_assignments AS la
      ON la.duty_period_id = dp.duty_period_id
     AND la.status IN ('ACTIVE', 'COMPLETED', 'FLAGGED')
    JOIN required_positions AS rp
      ON rp.required_position_id = la.required_position_id
    JOIN flight_legs AS fl
      ON fl.flight_leg_id = rp.flight_leg_id
     AND fl.leg_status <> 'CANCELLED'
    JOIN flights AS f
      ON f.flight_id = fl.flight_id
    JOIN airports AS dep
      ON dep.airport_id = fl.dep_airport_id
    JOIN airports AS arr
      ON arr.airport_id = fl.arr_airport_id
    WHERE dp.status IN ('ACTIVE', 'COMPLETED')
),
duty_summary AS (
    SELECT
        dl.duty_period_id,
        dl.crew_member_id,
        MIN(dl.sched_dep_ts) AS duty_first_dep_ts,
        MAX(dl.sched_arr_ts) AS duty_last_arr_ts,
        STRING_AGG(DISTINCT dl.flight_no, ', ' ORDER BY dl.flight_no) AS flights_flown
    FROM duty_legs AS dl
    GROUP BY dl.duty_period_id, dl.crew_member_id
),
duty_bounds AS (
    SELECT
        ds.*,
        first_leg.dep_airport AS first_departure_airport,
        last_leg.arr_airport  AS last_arrival_airport
    FROM duty_summary AS ds
    JOIN duty_legs AS first_leg
      ON first_leg.duty_period_id = ds.duty_period_id
     AND first_leg.dep_order = 1
    JOIN duty_legs AS last_leg
      ON last_leg.duty_period_id = ds.duty_period_id
     AND last_leg.arr_order = 1
)
SELECT
    cm.crew_member_id,
    cm.employee_no,
    cm.full_name,
    r.rank_code,
    hb.base_code                                           AS home_base,
    hb_ap.airport_code                                     AS home_base_airport,
    db.duty_period_id,
    db.duty_first_dep_ts AT TIME ZONE 'UTC'                AS duty_first_dep_utc,
    db.duty_last_arr_ts AT TIME ZONE 'UTC'                 AS duty_last_arr_utc,
    db.flights_flown,
    db.first_departure_airport,
    db.last_arrival_airport,
    CASE
        WHEN db.first_departure_airport <> hb_ap.airport_code
         AND db.last_arrival_airport  <> hb_ap.airport_code THEN 'BOTH'
        WHEN db.first_departure_airport <> hb_ap.airport_code THEN 'DEPARTURE_MISMATCH'
        ELSE 'RETURN_MISMATCH'
    END                                                    AS mismatch_type
FROM duty_bounds AS db
JOIN crew_members AS cm
  ON cm.crew_member_id = db.crew_member_id
JOIN ranks AS r
  ON r.rank_id = cm.rank_id
JOIN bases AS hb
  ON hb.base_id = cm.home_base_id
JOIN airports AS hb_ap
  ON hb_ap.airport_id = hb.airport_id
WHERE db.first_departure_airport <> hb_ap.airport_code
   OR db.last_arrival_airport  <> hb_ap.airport_code
ORDER BY cm.crew_member_id, db.duty_first_dep_ts;


-- ============================================================================
-- EQ8 — CREW UTILIZATION BY RANK (R03 ANALYTICS)
-- ----------------------------------------------------------------------------
-- Aggregates December 2026 duty hours (ACTIVE/COMPLETED duties), duty counts
-- and live leg assignments per rank. DELETED/SUPERSEDED/CANCELLED placements
-- are excluded from leg counts. DENSE_RANK orders ranks by total duty hours.
-- ============================================================================
WITH params AS (
    SELECT DATE '2026-12-01'::DATE AS window_start, DATE '2026-12-31'::DATE AS window_end
),
crew_duty AS (
    SELECT
        dp.crew_member_id,
        COUNT(*) AS duty_count,
        SUM(EXTRACT(EPOCH FROM (dp.release_ts - dp.report_ts))::NUMERIC / 3600.0) AS duty_hours
    FROM duty_periods AS dp
    CROSS JOIN params AS p
    WHERE dp.status IN ('ACTIVE', 'COMPLETED')
      AND (dp.report_ts AT TIME ZONE 'UTC')::DATE BETWEEN p.window_start AND p.window_end
    GROUP BY dp.crew_member_id
),
crew_legs AS (
    SELECT
        dp.crew_member_id,
        COUNT(*) AS leg_assignment_count
    FROM leg_assignments AS la
    JOIN duty_periods AS dp
      ON dp.duty_period_id = la.duty_period_id
    JOIN required_positions AS rp
      ON rp.required_position_id = la.required_position_id
    JOIN flight_legs AS fl
      ON fl.flight_leg_id = rp.flight_leg_id
    CROSS JOIN params AS p
    WHERE la.status IN ('ACTIVE', 'COMPLETED')
      AND (fl.sched_dep_ts AT TIME ZONE 'UTC')::DATE BETWEEN p.window_start AND p.window_end
    GROUP BY dp.crew_member_id
),
rank_rollup AS (
    SELECT
        r.rank_id,
        r.rank_code,
        r.rank_name,
        COUNT(DISTINCT cm.crew_member_id) AS total_crew,
        COUNT(DISTINCT cm.crew_member_id) FILTER (WHERE cm.is_active) AS active_crew,
        COUNT(DISTINCT cm.crew_member_id) FILTER (WHERE cd.duty_count IS NOT NULL) AS crew_with_duties,
        COALESCE(SUM(cd.duty_count), 0) AS total_duties,
        COALESCE(SUM(cd.duty_hours), 0) AS total_duty_hours,
        COALESCE(SUM(cl.leg_assignment_count), 0) AS total_leg_assignments
    FROM ranks AS r
    LEFT JOIN crew_members AS cm
      ON cm.rank_id = r.rank_id
    LEFT JOIN crew_duty AS cd
      ON cd.crew_member_id = cm.crew_member_id
    LEFT JOIN crew_legs AS cl
      ON cl.crew_member_id = cm.crew_member_id
    GROUP BY r.rank_id, r.rank_code, r.rank_name
)
SELECT
    rank_code,
    rank_name,
    active_crew,
    crew_with_duties,
    total_duties,
    ROUND(total_duty_hours, 2) AS total_duty_hours,
    CASE WHEN total_duties > 0
         THEN ROUND(total_duty_hours / total_duties, 2)
         ELSE 0.00 END        AS avg_hours_per_duty,
    CASE WHEN active_crew > 0
         THEN ROUND(total_duty_hours / active_crew, 2)
         ELSE 0.00 END        AS avg_hours_per_active_crew,
    total_leg_assignments,
    DENSE_RANK() OVER (ORDER BY total_duty_hours DESC) AS utilization_rank
FROM rank_rollup
ORDER BY total_duty_hours DESC, rank_code;


-- ============================================================================
-- EQ9 — FLAGGED ASSIGNMENT EXCEPTION QUEUE WITH ABSENCE EVIDENCE (R08, R10)
-- ----------------------------------------------------------------------------
-- Lists every assignment that is currently FLAGGED (auto-flagged by sick call
-- or schedule/credential disruption triggers) together with the leg, slot,
-- duty window and the overlapping absence report when one exists.
-- ============================================================================
SELECT
    la.leg_assignment_id,
    la.status                                         AS assignment_status,
    fl.flight_leg_id                                  AS leg_id,
    f.carrier_code || ' ' || f.flight_no              AS flight_no,
    fl.leg_seq,
    dep.airport_code || ' -> ' || arr.airport_code    AS route,
    fl.sched_dep_ts AT TIME ZONE 'UTC'                AS sched_dep_utc,
    fl.leg_status,
    cp.position_code,
    cm.crew_member_id,
    cm.employee_no,
    cm.full_name                                      AS crew_name,
    dp.duty_period_id,
    dp.report_ts AT TIME ZONE 'UTC'                   AS duty_report_utc,
    dp.release_ts AT TIME ZONE 'UTC'                  AS duty_release_utc,
    a.report_ref                                      AS overlapping_absence_ref,
    a.absence_type                                    AS overlapping_absence_type,
    a.start_ts AT TIME ZONE 'UTC'                     AS absence_start_utc,
    a.end_ts AT TIME ZONE 'UTC'                       AS absence_end_utc
FROM leg_assignments AS la
JOIN duty_periods AS dp
  ON dp.duty_period_id = la.duty_period_id
JOIN crew_members AS cm
  ON cm.crew_member_id = dp.crew_member_id
JOIN required_positions AS rp
  ON rp.required_position_id = la.required_position_id
JOIN crew_positions AS cp
  ON cp.crew_position_id = rp.crew_position_id
JOIN flight_legs AS fl
  ON fl.flight_leg_id = rp.flight_leg_id
JOIN flights AS f
  ON f.flight_id = fl.flight_id
JOIN airports AS dep
  ON dep.airport_id = fl.dep_airport_id
JOIN airports AS arr
  ON arr.airport_id = fl.arr_airport_id
LEFT JOIN absences AS a
  ON a.crew_member_id = cm.crew_member_id
 AND tstzrange(a.start_ts, a.end_ts, '[)')
     && tstzrange(fl.sched_dep_ts, fl.sched_arr_ts, '[)')
WHERE la.status = 'FLAGGED'
ORDER BY fl.sched_dep_ts, la.leg_assignment_id;

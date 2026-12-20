-- ============================================================================
-- IDEA 3: LEGAL TO FLY — EDGE-CASE & BOUNDARY VERIFICATION TEST SUITE
-- File: tests/edge_case_tests.sql
-- Original author: Ahmed Sabry Hamza Heikal (ID: 931230030)
-- Schema alignment: rewritten for the locked 17-table Gate 2 schema
--                   (01_schema.sql) + seed dataset (02_seed_data.sql)
-- Execution: psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db \
--              -f airline-roster-db/tests/edge_case_tests.sql
-- Description: Verifies positive boundary cases seeded in 02_seed_data.sql
--              and negative constraint/trigger rejections. All tests run inside
--              one rolled-back transaction, so the database is left unchanged.
-- ============================================================================

\set ON_ERROR_STOP on

SET TIME ZONE 'UTC';

BEGIN;

-- ============================================================================
-- TEST 1: Row-count verification across all 17 tables (>= 15 for core entities)
-- ============================================================================
SELECT table_name, row_count
FROM (
    SELECT 'crew_members'                AS table_name, COUNT(*) AS row_count FROM crew_members                UNION ALL
    SELECT 'crew_qualifications',                        COUNT(*)              FROM crew_qualifications        UNION ALL
    SELECT 'aircraft_types',                             COUNT(*)              FROM aircraft_types             UNION ALL
    SELECT 'airports',                                   COUNT(*)              FROM airports                   UNION ALL
    SELECT 'flights',                                    COUNT(*)              FROM flights                    UNION ALL
    SELECT 'flight_legs',                                COUNT(*)              FROM flight_legs                UNION ALL
    SELECT 'required_positions',                         COUNT(*)              FROM required_positions         UNION ALL
    SELECT 'duty_periods',                               COUNT(*)              FROM duty_periods               UNION ALL
    SELECT 'leg_assignments',                            COUNT(*)              FROM leg_assignments            UNION ALL
    SELECT 'absences',                                   COUNT(*)              FROM absences                   UNION ALL
    SELECT 'qualification_types',                        COUNT(*)              FROM qualification_types        UNION ALL
    SELECT 'ranks',                                      COUNT(*)              FROM ranks                      UNION ALL
    SELECT 'crew_positions',                             COUNT(*)              FROM crew_positions             UNION ALL
    SELECT 'rank_position_eligibilities',                COUNT(*)              FROM rank_position_eligibilities UNION ALL
    SELECT 'bases',                                      COUNT(*)              FROM bases                      UNION ALL
    SELECT 'roster_swaps',                               COUNT(*)              FROM roster_swaps               UNION ALL
    SELECT 'swap_items',                                 COUNT(*)              FROM swap_items
) counts
ORDER BY table_name;

-- ============================================================================
-- TEST 2 (R02): Overlapping active duties are blocked by GiST exclusion
-- ============================================================================
DO $$
DECLARE
    v_report TIMESTAMPTZ;
BEGIN
    SELECT report_ts INTO v_report
      FROM duty_periods
     WHERE crew_member_id = 1 AND status = 'ACTIVE'
     ORDER BY report_ts LIMIT 1;

    BEGIN
        INSERT INTO duty_periods (crew_member_id, report_ts, release_ts, status)
        VALUES (1, v_report + INTERVAL '1 hour', v_report + INTERVAL '3 hours', 'ACTIVE');
        RAISE EXCEPTION 'TEST 2 FAILED: overlapping duty accepted.';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'PASS [Test 2]: ex_duty_periods_no_overlap blocked overlapping duty.';
    END;
END $$;

-- ============================================================================
-- TEST 3 (R01): Qualification expiry must follow issue date
-- ============================================================================
DO $$
BEGIN
    BEGIN
        INSERT INTO crew_qualifications (
            crew_member_id, qualification_type_id, issuer, issuance_ref,
            issue_date, expiry_date, status
        ) VALUES (1, 1, 'TEST', 'TEST-BAD-DATES', DATE '2026-12-10', DATE '2026-12-10', 'ACTIVE');
        RAISE EXCEPTION 'TEST 3 FAILED: expiry_date <= issue_date accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS [Test 3]: CHECK (expiry_date > issue_date) blocked bad dates.';
    END;
END $$;

-- ============================================================================
-- TEST 4 (R05): Same crew member cannot hold two ACTIVE placements on one leg
-- ============================================================================
DO $$
DECLARE
    v_duty   INTEGER;
    v_reqpos INTEGER;
BEGIN
    -- Crew 16 is already ACTIVE on Leg 3 (FA). Reuse that duty and add a second
    -- ACTIVE placement on the Leg 3 CPT requirement.
    SELECT la.duty_period_id INTO v_duty
      FROM leg_assignments la
      JOIN required_positions rp ON rp.required_position_id = la.required_position_id
     WHERE rp.flight_leg_id = 3 AND la.status = 'ACTIVE'
       AND la.duty_period_id IN (SELECT duty_period_id FROM duty_periods WHERE crew_member_id = 16)
     LIMIT 1;

    SELECT rp.required_position_id INTO v_reqpos
      FROM required_positions rp
      JOIN crew_positions cp ON cp.crew_position_id = rp.crew_position_id
     WHERE rp.flight_leg_id = 3 AND cp.position_code = 'CPT'
     LIMIT 1;

    BEGIN
        INSERT INTO leg_assignments (duty_period_id, required_position_id, assignment_version, status)
        VALUES (v_duty, v_reqpos, 2, 'ACTIVE');
        RAISE EXCEPTION 'TEST 4 FAILED: duplicate ACTIVE crew/leg placement accepted.';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS [Test 4]: trg_leg_assignments_unique_active_crew_leg blocked double-booking.';
    END;
END $$;

-- ============================================================================
-- TEST 5 (R06): Leg must fit inside the duty window
-- ============================================================================
DO $$
DECLARE
    v_reqpos INTEGER;
BEGIN
    SELECT rp.required_position_id INTO v_reqpos
      FROM required_positions rp
      JOIN crew_positions cp ON cp.crew_position_id = rp.crew_position_id
     WHERE rp.flight_leg_id = 3 AND cp.position_code = 'CPT'
     LIMIT 1;

    BEGIN
        -- Duty 08:00-09:00 UTC on 15 Dec (a free slot for crew 8) does not
        -- contain Leg 3 (2026-12-13 10:00-18:00 UTC).
        INSERT INTO duty_periods (crew_member_id, report_ts, release_ts, status)
        VALUES (8, TIMESTAMPTZ '2026-12-15 08:00:00+00', TIMESTAMPTZ '2026-12-15 09:00:00+00', 'ACTIVE');

        INSERT INTO leg_assignments (duty_period_id, required_position_id, assignment_version, status)
        VALUES (currval(pg_get_serial_sequence('duty_periods', 'duty_period_id')), v_reqpos, 1, 'ACTIVE');
        RAISE EXCEPTION 'TEST 5 FAILED: leg outside duty window accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'PASS [Test 5]: trg_leg_assignments_duty_window blocked leg outside duty window.';
    END;
END $$;

-- ============================================================================
-- TEST 6 (R08): Sick call auto-flags the affected future assignment in the seed
-- ============================================================================
SELECT la.leg_assignment_id, la.status AS assignment_status, a.report_ref, a.absence_type
FROM leg_assignments la
JOIN duty_periods dp ON dp.duty_period_id = la.duty_period_id
JOIN required_positions rp ON rp.required_position_id = la.required_position_id
JOIN flight_legs fl ON fl.flight_leg_id = rp.flight_leg_id
JOIN absences a ON a.crew_member_id = dp.crew_member_id
WHERE la.status = 'FLAGGED'
  AND tstzrange(a.start_ts, a.end_ts, '[)') && tstzrange(fl.sched_dep_ts, fl.sched_arr_ts, '[)');

-- ============================================================================
-- TEST 7: Seeded boundary cases
-- ============================================================================
-- 7a. Qualifications expiring within 30 days and assigned after expiry.
--     Expected: 3 rows (crew 2 MED-CL1, crew 6 TR-B77W, crew 17 SEP-GEN).
SELECT cm.crew_member_id, cm.employee_no, cm.full_name, qt.qual_code,
       cq.expiry_date, fl.flight_leg_id,
       (fl.sched_dep_ts AT TIME ZONE 'UTC')::DATE AS leg_dep_date_utc
FROM crew_qualifications cq
JOIN crew_members cm ON cm.crew_member_id = cq.crew_member_id
JOIN qualification_types qt ON qt.qualification_type_id = cq.qualification_type_id
JOIN duty_periods dp ON dp.crew_member_id = cm.crew_member_id
JOIN leg_assignments la ON la.duty_period_id = dp.duty_period_id
JOIN required_positions rp ON rp.required_position_id = la.required_position_id
JOIN flight_legs fl ON fl.flight_leg_id = rp.flight_leg_id
WHERE cq.status = 'ACTIVE'
  AND cq.expiry_date > DATE '2026-12-12'
  AND cq.expiry_date <= DATE '2027-01-11'
  AND la.status IN ('ACTIVE', 'FLAGGED', 'COMPLETED')
  AND (fl.sched_arr_ts AT TIME ZONE 'UTC')::DATE > cq.expiry_date
ORDER BY cm.crew_member_id;

-- 7b. Engineered rest gap < 12h in the seed: crew 7 before Leg 3.
--     Crew 7 released at 2026-12-13 07:30 UTC; Leg 3 departs 10:00 UTC.
--     Expected: rest_hours = 2.50 (fails the 12h rule, so MQ1 excludes crew 7).
SELECT cm.crew_member_id,
       cm.full_name,
       fl.sched_dep_ts AS leg_dep_utc,
       last_duty.last_release_utc,
       ROUND(EXTRACT(EPOCH FROM (fl.sched_dep_ts - last_duty.last_release_utc)) / 3600.0, 2) AS rest_hours
FROM crew_members cm
CROSS JOIN flight_legs fl
CROSS JOIN LATERAL (
    SELECT MAX(dp.release_ts) AS last_release_utc
    FROM duty_periods dp
    WHERE dp.crew_member_id = cm.crew_member_id
      AND dp.status IN ('ACTIVE', 'COMPLETED')
      AND dp.release_ts <= fl.sched_dep_ts
) last_duty
WHERE cm.crew_member_id = 7
  AND fl.flight_leg_id = 3;

-- 7c. Chained approved swaps on Leg 1 (v1 -> v2 -> v3).
--     Expected: 2 APPROVED swaps with SUPERSEDED outgoing versions and one ACTIVE v3.
SELECT rs.swap_ref, rs.status AS swap_status,
       la_out.leg_assignment_id AS outgoing_assignment_id,
       la_out.assignment_version AS outgoing_version,
       la_out.status AS outgoing_status,
       la_rep.leg_assignment_id AS replacement_assignment_id,
       la_rep.assignment_version AS replacement_version,
       la_rep.status AS replacement_status
FROM roster_swaps rs
JOIN swap_items si ON si.roster_swap_id = rs.roster_swap_id
JOIN leg_assignments la_out ON la_out.leg_assignment_id = si.outgoing_assignment_id
JOIN required_positions rp ON rp.required_position_id = la_out.required_position_id
LEFT JOIN leg_assignments la_rep ON la_rep.leg_assignment_id = si.replacement_assignment_id
WHERE rp.flight_leg_id = 1
ORDER BY rs.swap_ref;

-- 7d. Understaffed legs: 15 (leg, position) rows and 17 open slots.
SELECT COUNT(*) AS understaffed_rows, SUM(missing_count) AS open_slots
FROM (
    SELECT rp.required_position_id,
           rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') AS missing_count
    FROM required_positions rp
    JOIN flight_legs fl ON fl.flight_leg_id = rp.flight_leg_id
    LEFT JOIN leg_assignments la ON la.required_position_id = rp.required_position_id
    WHERE fl.leg_status NOT IN ('CANCELLED', 'COMPLETED')
    GROUP BY rp.required_position_id, rp.min_count
    HAVING rp.min_count - COUNT(la.leg_assignment_id) FILTER (WHERE la.status = 'ACTIVE') > 0
) shortages;

ROLLBACK;




-- ============================================================================
-- IDEA 3: LEGAL TO FLY — EDGE-CASE & BOUNDARY VERIFICATION TEST SUITE
-- File: tests/edge_case_tests.sql
-- Author: Ahmed Sabry Hamza Heikal (ID: 931230030)
-- Description: Verifies both positive boundary test cases seeded in 02_seed_data.sql
--              and negative trigger-enforced rejections (attempting illegal inserts
--              inside rolled-back DO blocks so zero constraint errors escape).
-- ============================================================================

SET search_path TO crew_rostering;

-- ============================================================================
-- TEST 1: Row-Count Verification (>= 15 rows across core tables)
-- ============================================================================
SELECT table_name, row_count
FROM (
    SELECT 'airport'            AS table_name, COUNT(*) AS row_count FROM airport            UNION ALL
    SELECT 'aircraft_type',                    COUNT(*)              FROM aircraft_type      UNION ALL
    SELECT 'crew_member',                      COUNT(*)              FROM crew_member        UNION ALL
    SELECT 'qualification_type',               COUNT(*)              FROM qualification_type UNION ALL
    SELECT 'crew_qualification',               COUNT(*)              FROM crew_qualification UNION ALL
    SELECT 'flight',                           COUNT(*)              FROM flight             UNION ALL
    SELECT 'flight_leg',                       COUNT(*)              FROM flight_leg         UNION ALL
    SELECT 'leg_position_req',                 COUNT(*)              FROM leg_position_req   UNION ALL
    SELECT 'duty_period',                      COUNT(*)              FROM duty_period        UNION ALL
    SELECT 'assignment',                       COUNT(*)              FROM assignment         UNION ALL
    SELECT 'crew_swap',                        COUNT(*)              FROM crew_swap          UNION ALL
    SELECT 'absence',                          COUNT(*)              FROM absence
) counts
ORDER BY table_name;

-- ============================================================================
-- TEST 2: Trigger Enforcement — Block Duty Period with < 12 Hours Rest
-- ============================================================================
DO $$
BEGIN
    INSERT INTO crew_rostering.duty_period (crew_id, pairing_code, duty_type, duty_start_utc, duty_end_utc)
    VALUES (1, 'TEST-REST-FAIL', 'FLIGHT', '2026-12-12 22:00:00+00', '2026-12-13 04:00:00+00');
    RAISE EXCEPTION 'TEST FAILED: Expected trigger trg_validate_duty_rest to reject 7.5h rest gap!';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLERRM LIKE '%REGULATORY VIOLATION%' THEN
            RAISE NOTICE 'PASS [Test 2]: trg_validate_duty_rest blocked <12h rest (%).', SQLERRM;
        ELSE
            RAISE;
        END IF;
END $$;

-- ============================================================================
-- TEST 3: Trigger Enforcement — Block Assignment Without Valid Aircraft Rating
-- ============================================================================
DO $$
BEGIN
    -- Crew 9 (FO. Rami) holds A320 only, NOT B77W (Leg 3)
    INSERT INTO crew_rostering.duty_period (duty_id, crew_id, pairing_code, duty_type, duty_start_utc, duty_end_utc)
    VALUES (9901, 9, 'TEST-QUAL-FAIL', 'FLIGHT', '2026-12-13 08:30:00+00', '2026-12-13 19:00:00+00');

    INSERT INTO crew_rostering.assignment (leg_id, crew_id, duty_id, rank_code, assignment_role_type, status)
    VALUES (3, 9, 9901, 'FO', 'OPERATING', 'ACTIVE');

    RAISE EXCEPTION 'TEST FAILED: Expected trigger trg_validate_assignment_legality to reject missing B77W rating!';
EXCEPTION
    WHEN OTHERS THEN
        DELETE FROM crew_rostering.duty_period WHERE duty_id = 9901;
        IF SQLERRM LIKE '%RULE VIOLATION%' THEN
            RAISE NOTICE 'PASS [Test 3]: trg_validate_assignment_legality blocked unrated aircraft assignment (%).', SQLERRM;
        ELSE
            RAISE;
        END IF;
END $$;

-- ============================================================================
-- TEST 4: Trigger Enforcement — Block Assignment Overlapping Active Sickness
-- ============================================================================
DO $$
BEGIN
    -- Crew 15 (FA. Nourhan) has SICK absence 2026-12-14 to 2026-12-15
    INSERT INTO crew_rostering.assignment (leg_id, crew_id, duty_id, rank_code, assignment_role_type, status)
    VALUES (5, 15, 14, 'FA', 'OPERATING', 'ACTIVE');

    RAISE EXCEPTION 'TEST FAILED: Expected trigger trg_validate_assignment_legality to reject assignment during SICK absence!';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLERRM LIKE '%RULE VIOLATION%' THEN
            RAISE NOTICE 'PASS [Test 4]: trg_validate_assignment_legality blocked assignment during active absence (%).', SQLERRM;
        ELSE
            RAISE;
        END IF;
END $$;

-- ============================================================================
-- TEST 5: Verify Boundary Cases Seeded in Database (Rest <12h, Expiring <=30d,
--         Missing Positions, Chained Swaps, and Home-Base Mismatches)
-- ============================================================================
-- 5a. Expiring qualifications within 30 days assigned post-expiry (3 rows expected)
SELECT cm.employee_no, cm.full_name, cq.qual_code, cq.expiry_date, fl.leg_id, fl.scheduled_dep_utc::DATE AS flight_date
FROM crew_qualification cq
JOIN crew_member cm ON cm.crew_id = cq.crew_id
JOIN assignment a ON a.crew_id = cm.crew_id AND a.status = 'ACTIVE'
JOIN flight_leg fl ON fl.leg_id = a.leg_id
WHERE cq.expiry_date BETWEEN DATE '2026-12-11' AND DATE '2027-01-10'
  AND fl.scheduled_dep_utc::DATE > cq.expiry_date;

-- 5b. Chained swap lineage on Leg 1 (Assignment 1 -> Swap 1 APPROVED -> Assignment 2 -> Swap 2 PENDING)
SELECT cs.swap_id, cs.original_assignment_id, a.status AS orig_asgn_status, cs.target_crew_id, cs.status AS swap_status, cs.decision_note
FROM crew_swap cs
JOIN assignment a ON a.assignment_id = cs.original_assignment_id
WHERE a.leg_id = 1
ORDER BY cs.swap_id;


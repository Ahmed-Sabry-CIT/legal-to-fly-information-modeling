-- ============================================================================
-- Legal to Fly — Automated DDL Constraint, Trigger & Function Test Suite
-- ============================================================================
-- Author:      Shehab Hossam El-Din Helmy Mohamed (Student ID: 931230153)
-- Milestone:   Gate 2 — Day 10 Validation Suite (12 December 2026)
-- Execution:   psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/tests/ddl_verification_tests.sql
--
-- Purpose:
--   Runs inside a single rolled-back transaction (BEGIN ... ROLLBACK) using
--   seed-safe isolated fixture codes and dynamic catalog lookups so it executes
--   cleanly on BOTH an empty schema AND a pre-seeded database, exercising:
--     * Core R01 CHECK constraints (dates, codes, categories, revocation, swaps)
--     * R02 GiST EXCLUDE overlap blocking + dual-sided 12h/11h59m rest check
--     * All 8 triggers (4 BEFORE guards + 4 AFTER auto-flagging triggers)
--     * Both STABLE validation functions (fn_check_duty_rest_gap, fn_check_assignment_eligibility)
--     * Referential integrity actions (ON DELETE RESTRICT and ON DELETE CASCADE)
-- ============================================================================

\set ON_ERROR_STOP on

BEGIN;

DO $$
DECLARE
    -- Resolved catalog IDs (seed-safe even when 02_seed_data.sql is already loaded)
    v_rank_cpt    INTEGER;
    v_rank_fo     INTEGER;
    v_rank_fa     INTEGER;
    v_pos_cpt     INTEGER;
    v_pos_fo      INTEGER;
    v_pos_fa      INTEGER;

    -- Isolated test fixture IDs
    v_ap_1        INTEGER;
    v_ap_2        INTEGER;
    v_ap_3        INTEGER;
    v_base_1      INTEGER;
    v_crew_1      INTEGER;
    v_crew_2      INTEGER;
    v_crew_3      INTEGER;
    v_crew_4      INTEGER;
    v_ac_1        INTEGER;
    v_ac_2        INTEGER;
    v_qt_tr1      INTEGER;
    v_qt_tr2      INTEGER;
    v_qt_med      INTEGER;
    v_qt_eng      INTEGER;
    v_cq_tr4      INTEGER;
    v_fl_1        INTEGER;
    v_fl_draft    INTEGER;
    v_leg_1       INTEGER;
    v_leg_2       INTEGER;
    v_leg_draft   INTEGER;
    v_rp_l1_cpt   INTEGER;
    v_rp_l1_fo    INTEGER;
    v_rp_l2_cpt   INTEGER;
    v_dp_1        INTEGER;
    v_dp_2        INTEGER;
    v_dp_3        INTEGER;
    v_dp_4        INTEGER;
    v_dp_5        INTEGER;
    v_dp_7        INTEGER;
    v_asgn_1      INTEGER;
    v_asgn_2      INTEGER;
    v_asgn_3      INTEGER;
    v_asgn_4      INTEGER;
    v_asgn_5      INTEGER;
    v_asgn_6      INTEGER;
    v_asgn_7      INTEGER;
    v_asgn_8      INTEGER;
    v_swap_1      INTEGER;
    v_swap_empty  INTEGER;
    v_swap_c1     INTEGER;
    v_swap_c2     INTEGER;
    v_swap_dup    INTEGER;
    v_si_c1       INTEGER;

    -- Assertion locals
    v_before_ok   BOOLEAN;
    v_after_ok    BOOLEAN;
    v_st_1        VARCHAR(16);
    v_st_2        VARCHAR(16);
    v_cnt         INTEGER;
BEGIN
    -- ------------------------------------------------------------------------
    -- 0. Seed-Safe Fixture Initialization Across All 17 Tables
    --    Uses MAX(id)+1 guards for allowlisted catalog tables and explicit
    --    990xxx IDs + isolated ZZ*/DDL-* codes for test records so this suite
    --    passes on BOTH an empty DB and a DB already seeded with explicit IDs.
    -- ------------------------------------------------------------------------
    IF NOT EXISTS (SELECT 1 FROM ranks WHERE rank_code = 'CPT') THEN
        INSERT INTO ranks (rank_id, rank_code, rank_name)
        SELECT COALESCE(MAX(rank_id), 0) + 1, 'CPT', 'Captain' FROM ranks;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM ranks WHERE rank_code = 'FO') THEN
        INSERT INTO ranks (rank_id, rank_code, rank_name)
        SELECT COALESCE(MAX(rank_id), 0) + 1, 'FO', 'First Officer' FROM ranks;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM ranks WHERE rank_code = 'FA') THEN
        INSERT INTO ranks (rank_id, rank_code, rank_name)
        SELECT COALESCE(MAX(rank_id), 0) + 1, 'FA', 'Flight Attendant' FROM ranks;
    END IF;

    SELECT rank_id INTO v_rank_cpt FROM ranks WHERE rank_code = 'CPT';
    SELECT rank_id INTO v_rank_fo  FROM ranks WHERE rank_code = 'FO';
    SELECT rank_id INTO v_rank_fa  FROM ranks WHERE rank_code = 'FA';

    IF NOT EXISTS (SELECT 1 FROM crew_positions WHERE position_code = 'CPT') THEN
        INSERT INTO crew_positions (crew_position_id, position_code, position_name, requires_type_rating)
        SELECT COALESCE(MAX(crew_position_id), 0) + 1, 'CPT', 'Captain', TRUE FROM crew_positions;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM crew_positions WHERE position_code = 'FO') THEN
        INSERT INTO crew_positions (crew_position_id, position_code, position_name, requires_type_rating)
        SELECT COALESCE(MAX(crew_position_id), 0) + 1, 'FO', 'First Officer', TRUE FROM crew_positions;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM crew_positions WHERE position_code = 'FA') THEN
        INSERT INTO crew_positions (crew_position_id, position_code, position_name, requires_type_rating)
        SELECT COALESCE(MAX(crew_position_id), 0) + 1, 'FA', 'Flight Attendant', FALSE FROM crew_positions;
    END IF;

    SELECT crew_position_id INTO v_pos_cpt FROM crew_positions WHERE position_code = 'CPT';
    SELECT crew_position_id INTO v_pos_fo  FROM crew_positions WHERE position_code = 'FO';
    SELECT crew_position_id INTO v_pos_fa  FROM crew_positions WHERE position_code = 'FA';

    INSERT INTO rank_position_eligibilities (rank_id, crew_position_id) VALUES
        (v_rank_cpt, v_pos_cpt),
        (v_rank_cpt, v_pos_fo),
        (v_rank_fo,  v_pos_fo),
        (v_rank_fa,  v_pos_fa)
    ON CONFLICT (rank_id, crew_position_id) DO NOTHING;

    -- Isolated airport, base, aircraft, qualification, crew, and flight codes (explicit 990xxx IDs)
    INSERT INTO airports (airport_id, airport_code, airport_name, timezone_name)
    VALUES (990001, 'ZZAA', 'DDL Test Origin Airport', 'Africa/Cairo')
    RETURNING airport_id INTO v_ap_1;

    INSERT INTO airports (airport_id, airport_code, airport_name, timezone_name)
    VALUES (990002, 'ZZBB', 'DDL Test Midpoint Airport', 'Africa/Cairo')
    RETURNING airport_id INTO v_ap_2;

    INSERT INTO airports (airport_id, airport_code, airport_name, timezone_name)
    VALUES (990003, 'ZZCC', 'DDL Test Alternate Airport', 'Africa/Cairo')
    RETURNING airport_id INTO v_ap_3;

    INSERT INTO bases (base_id, base_code, airport_id)
    VALUES (990001, 'DDL-BASE-01', v_ap_1)
    RETURNING base_id INTO v_base_1;

    INSERT INTO crew_members (crew_member_id, employee_no, full_name, rank_id, home_base_id)
    VALUES (990001, 'DDL-EMP-01', 'Nadia Farouk Test', v_rank_cpt, v_base_1)
    RETURNING crew_member_id INTO v_crew_1;

    INSERT INTO crew_members (crew_member_id, employee_no, full_name, rank_id, home_base_id)
    VALUES (990002, 'DDL-EMP-02', 'Omar Selim Test', v_rank_fo, v_base_1)
    RETURNING crew_member_id INTO v_crew_2;

    INSERT INTO crew_members (crew_member_id, employee_no, full_name, rank_id, home_base_id)
    VALUES (990003, 'DDL-EMP-03', 'Hala Nabil Test', v_rank_fa, v_base_1)
    RETURNING crew_member_id INTO v_crew_3;

    INSERT INTO crew_members (crew_member_id, employee_no, full_name, rank_id, home_base_id)
    VALUES (990004, 'DDL-EMP-04', 'Tarek Mansour Test', v_rank_cpt, v_base_1)
    RETURNING crew_member_id INTO v_crew_4;

    INSERT INTO aircraft_types (aircraft_type_id, type_code, family)
    VALUES (990001, 'T737', 'Test Boeing 737')
    RETURNING aircraft_type_id INTO v_ac_1;

    INSERT INTO aircraft_types (aircraft_type_id, type_code, family)
    VALUES (990002, 'T320', 'Test Airbus A320')
    RETURNING aircraft_type_id INTO v_ac_2;

    INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
    VALUES (990001, 'DDL-TR-T737', 'Test T737 Type Rating', 'TYPE_RATING', v_ac_1)
    RETURNING qualification_type_id INTO v_qt_tr1;

    INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
    VALUES (990002, 'DDL-TR-T320', 'Test T320 Type Rating', 'TYPE_RATING', v_ac_2)
    RETURNING qualification_type_id INTO v_qt_tr2;

    INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
    VALUES (990003, 'DDL-MED-C1', 'Test Class 1 Medical', 'MEDICAL', NULL)
    RETURNING qualification_type_id INTO v_qt_med;

    INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
    VALUES (990004, 'DDL-LNG-ENG', 'Test English Level', 'LANGUAGE', NULL)
    RETURNING qualification_type_id INTO v_qt_eng;

    INSERT INTO crew_qualifications (
        crew_qualification_id, crew_member_id, qualification_type_id, issuer, issuance_ref,
        issue_date, expiry_date, proficiency_level, status
    ) VALUES
        (990001, v_crew_1, v_qt_tr1, 'ECAA', 'DDL-REF-TR1', DATE '2024-01-01', DATE '2028-12-31', NULL, 'ACTIVE'),
        (990002, v_crew_1, v_qt_med, 'ECAA', 'DDL-REF-MD1', DATE '2026-01-01', DATE '2027-06-30', NULL, 'ACTIVE'),
        (990003, v_crew_1, v_qt_eng, 'ECAA', 'DDL-REF-LG1', DATE '2024-01-01', DATE '2028-01-01', 5,    'ACTIVE'),
        (990004, v_crew_2, v_qt_tr1, 'ECAA', 'DDL-REF-TR2', DATE '2024-01-01', DATE '2028-12-31', NULL, 'ACTIVE'),
        (990005, v_crew_2, v_qt_med, 'ECAA', 'DDL-REF-MD2', DATE '2026-01-01', DATE '2027-06-30', NULL, 'ACTIVE'),
        (990006, v_crew_4, v_qt_med, 'ECAA', 'DDL-REF-MD4', DATE '2026-01-01', DATE '2027-06-30', NULL, 'ACTIVE');

    INSERT INTO crew_qualifications (
        crew_qualification_id, crew_member_id, qualification_type_id, issuer, issuance_ref,
        issue_date, expiry_date, status
    ) VALUES (
        990007, v_crew_4, v_qt_tr1, 'ECAA', 'DDL-REF-TR4', DATE '2024-01-01', DATE '2028-12-31', 'ACTIVE'
    ) RETURNING crew_qualification_id INTO v_cq_tr4;

    INSERT INTO flights (flight_id, carrier_code, flight_no, operating_date, occurrence_no)
    VALUES (990001, 'ZZ', '9901', DATE '2026-12-10', 1)
    RETURNING flight_id INTO v_fl_1;

    INSERT INTO flight_legs (
        flight_leg_id, flight_id, leg_seq, dep_airport_id, arr_airport_id, aircraft_type_id,
        sched_dep_ts, sched_arr_ts, leg_status
    ) VALUES (
        990001, v_fl_1, 1, v_ap_1, v_ap_2, v_ac_1,
        TIMESTAMPTZ '2026-12-10 08:00:00+02', TIMESTAMPTZ '2026-12-10 09:30:00+02', 'PUBLISHED'
    ) RETURNING flight_leg_id INTO v_leg_1;

    INSERT INTO flight_legs (
        flight_leg_id, flight_id, leg_seq, dep_airport_id, arr_airport_id, aircraft_type_id,
        sched_dep_ts, sched_arr_ts, leg_status
    ) VALUES (
        990002, v_fl_1, 2, v_ap_2, v_ap_1, v_ac_1,
        TIMESTAMPTZ '2026-12-10 10:30:00+02', TIMESTAMPTZ '2026-12-10 12:00:00+02', 'PUBLISHED'
    ) RETURNING flight_leg_id INTO v_leg_2;

    INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count)
    VALUES (990001, v_leg_1, v_pos_cpt, 1) RETURNING required_position_id INTO v_rp_l1_cpt;

    INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count)
    VALUES (990002, v_leg_1, v_pos_fo, 1) RETURNING required_position_id INTO v_rp_l1_fo;

    INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count)
    VALUES (990003, v_leg_2, v_pos_cpt, 1) RETURNING required_position_id INTO v_rp_l2_cpt;

    -- Duty periods: exact 12h00m rest (dp1 -> dp2), 11h59m rest (dp2 -> dp3), touching half-open '[)' (dp4 -> dp5)
    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990001, v_crew_1, TIMESTAMPTZ '2026-12-10 06:00:00+02', TIMESTAMPTZ '2026-12-10 14:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_1;

    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990002, v_crew_1, TIMESTAMPTZ '2026-12-11 02:00:00+02', TIMESTAMPTZ '2026-12-11 08:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_2;

    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990003, v_crew_1, TIMESTAMPTZ '2026-12-11 19:59:00+02', TIMESTAMPTZ '2026-12-12 01:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_3;

    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990004, v_crew_4, TIMESTAMPTZ '2026-12-10 06:00:00+02', TIMESTAMPTZ '2026-12-10 14:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_4;

    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990005, v_crew_4, TIMESTAMPTZ '2026-12-10 14:00:00+02', TIMESTAMPTZ '2026-12-10 18:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_5;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990001, v_dp_1, v_rp_l1_cpt, 1, 'ACTIVE')
    RETURNING leg_assignment_id INTO v_asgn_1;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990002, v_dp_1, v_rp_l2_cpt, 1, 'COMPLETED')
    RETURNING leg_assignment_id INTO v_asgn_2;

    -- ------------------------------------------------------------------------
    -- 1. Negative Tests for R01 CHECK Constraints (T01–T08)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO crew_qualifications (
            crew_qualification_id, crew_member_id, qualification_type_id, issuer, issuance_ref, issue_date, expiry_date
        ) VALUES (990101, v_crew_1, v_qt_tr1, 'ECAA', 'DDL-BAD-DT', DATE '2026-12-10', DATE '2026-12-10');
        RAISE EXCEPTION 'T01 FAILED: expiry_date = issue_date accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T01 PASSED: ck_crew_qualifications_dates rejected expiry_date <= issue_date.';
    END;

    BEGIN
        INSERT INTO ranks (rank_id, rank_code, rank_name) VALUES (990102, 'INVALID_RANK', 'Invalid');
        RAISE EXCEPTION 'T02 FAILED: invalid rank_code accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T02 PASSED: ck_ranks_rank_code rejected invalid rank_code.';
    END;

    BEGIN
        INSERT INTO crew_positions (crew_position_id, position_code, position_name) VALUES (990103, 'BADPOS', 'Bad Position');
        RAISE EXCEPTION 'T03 FAILED: invalid position_code accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T03 PASSED: ck_crew_positions_position_code rejected invalid position_code.';
    END;

    BEGIN
        INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
        VALUES (990104, 'DDL-TR-NULL', 'Broken Type Rating', 'TYPE_RATING', NULL);
        RAISE EXCEPTION 'T04 FAILED: TYPE_RATING with NULL aircraft_type_id accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T04 PASSED: ck_qual_types_category_aircraft rejected TYPE_RATING with NULL aircraft_type_id.';
    END;

    BEGIN
        INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id)
        VALUES (990105, 'DDL-MED-AC', 'Broken Medical', 'MEDICAL', v_ac_1);
        RAISE EXCEPTION 'T05 FAILED: MEDICAL with aircraft_type_id accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T05 PASSED: ck_qual_types_category_aircraft rejected MEDICAL with aircraft_type_id.';
    END;

    BEGIN
        INSERT INTO flight_legs (
            flight_leg_id, flight_id, leg_seq, dep_airport_id, arr_airport_id, aircraft_type_id,
            sched_dep_ts, sched_arr_ts
        ) VALUES (
            990106, v_fl_1, 99, v_ap_1, v_ap_1, v_ac_1,
            TIMESTAMPTZ '2026-12-10 15:00:00+02', TIMESTAMPTZ '2026-12-10 16:00:00+02'
        );
        RAISE EXCEPTION 'T06 FAILED: dep_airport_id = arr_airport_id accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T06 PASSED: ck_flight_legs_distinct_airports rejected identical dep/arr airports.';
    END;

    BEGIN
        INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count)
        VALUES (990107, v_leg_2, v_pos_fa, 0);
        RAISE EXCEPTION 'T07 FAILED: min_count = 0 accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T07 PASSED: ck_required_positions_min_count rejected min_count <= 0.';
    END;

    BEGIN
        INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts)
        VALUES (990108, v_crew_2, TIMESTAMPTZ '2026-12-10 10:00:00+02', TIMESTAMPTZ '2026-12-10 10:00:00+02');
        RAISE EXCEPTION 'T08 FAILED: release_ts <= report_ts accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T08 PASSED: ck_duty_periods_window rejected release_ts <= report_ts.';
    END;

    -- ------------------------------------------------------------------------
    -- 2. R02 GiST Exclusion Constraint & Dual-Sided Rest Validator (T09–T11)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
        VALUES (990109, v_crew_1, TIMESTAMPTZ '2026-12-10 13:00:00+02', TIMESTAMPTZ '2026-12-10 16:00:00+02', 'ACTIVE');
        RAISE EXCEPTION 'T09 FAILED: overlapping active duty period accepted.';
    EXCEPTION WHEN exclusion_violation THEN
        RAISE NOTICE 'T09 PASSED: ex_duty_periods_no_overlap rejected overlapping active duty.';
    END;

    -- T10: CANCELLED overlapping duty allowed for audit history
    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990006, v_crew_1, TIMESTAMPTZ '2026-12-10 13:00:00+02', TIMESTAMPTZ '2026-12-10 16:00:00+02', 'CANCELLED');
    RAISE NOTICE 'T10 PASSED: CANCELLED overlapping duty allowed for audit.';

    -- T11: fn_check_duty_rest_gap (12h00m BEFORE passes; 11h59m AFTER fails)
    SELECT is_compliant INTO v_before_ok
      FROM fn_check_duty_rest_gap(v_crew_1, v_dp_2, 12.0)
     WHERE direction = 'BEFORE';

    SELECT is_compliant INTO v_after_ok
      FROM fn_check_duty_rest_gap(v_crew_1, v_dp_2, 12.0)
     WHERE direction = 'AFTER';

    IF v_before_ok IS TRUE AND v_after_ok IS FALSE THEN
        RAISE NOTICE 'T11 PASSED: fn_check_duty_rest_gap passed 12h00m BEFORE and flagged 11h59m AFTER.';
    ELSE
        RAISE EXCEPTION 'T11 FAILED: expected BEFORE=TRUE, AFTER=FALSE; got BEFORE=%, AFTER=%.', v_before_ok, v_after_ok;
    END IF;

    -- ------------------------------------------------------------------------
    -- 3. R05, R06, R09 BEFORE Guard Triggers (T12–T15)
    -- ------------------------------------------------------------------------
    BEGIN
        INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
        VALUES (990112, v_dp_1, v_rp_l1_fo, 1, 'ACTIVE');
        RAISE EXCEPTION 'T12 FAILED: duplicate ACTIVE crew/leg placement accepted.';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'T12 PASSED: trg_leg_assignments_unique_active_crew_leg blocked duplicate active crew/leg.';
    END;

    BEGIN
        INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
        VALUES (990113, v_dp_5, v_rp_l1_cpt, 1, 'ACTIVE');
        RAISE EXCEPTION 'T13 FAILED: leg outside duty window accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T13 PASSED: trg_leg_assignments_duty_window blocked leg outside duty period.';
    END;

    INSERT INTO roster_swaps (roster_swap_id, swap_ref, status)
    VALUES (990001, 'DDL-SWAP-001', 'PENDING')
    RETURNING roster_swap_id INTO v_swap_1;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990003, v_dp_4, v_rp_l1_fo, 1, 'SUPERSEDED')
    RETURNING leg_assignment_id INTO v_asgn_3;

    BEGIN
        INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
        VALUES (990114, v_swap_1, v_asgn_1, v_asgn_3);
        RAISE EXCEPTION 'T14 FAILED: swap between mismatched required_position_id accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T14 PASSED: trg_swap_items_integrity blocked mismatched required_position_id swap.';
    END;

    INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
    VALUES (990001, v_swap_1, v_asgn_1, NULL);

    BEGIN
        UPDATE roster_swaps SET status = 'APPROVED' WHERE roster_swap_id = v_swap_1;
        RAISE EXCEPTION 'T15 FAILED: approving swap with NULL replacement accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T15 PASSED: trg_roster_swaps_approval_check blocked approval with NULL replacement.';
    END;

    -- ------------------------------------------------------------------------
    -- 4. R08 & R10 Auto-Flagging Triggers + Eligibility + Chained Swaps (T16–T24)
    -- ------------------------------------------------------------------------
    -- T16 (R08): Sick report flags ACTIVE Leg 1 and preserves COMPLETED Leg 2
    INSERT INTO absences (absence_id, crew_member_id, absence_type, start_ts, end_ts, report_ref)
    VALUES (
        990001, v_crew_1, 'SICK',
        TIMESTAMPTZ '2026-12-10 07:00:00+02', TIMESTAMPTZ '2026-12-10 23:00:00+02',
        'DDL-SICK-001'
    );

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_1;
    SELECT status INTO v_st_2 FROM leg_assignments WHERE leg_assignment_id = v_asgn_2;

    IF v_st_1 = 'FLAGGED' AND v_st_2 = 'COMPLETED' THEN
        RAISE NOTICE 'T16 PASSED: trg_absences_flag_future_assignments flagged ACTIVE leg and preserved COMPLETED leg.';
    ELSE
        RAISE EXCEPTION 'T16 FAILED: expected FLAGGED/COMPLETED, got %/%.', v_st_1, v_st_2;
    END IF;

    -- T17 (Layer 3): fn_check_assignment_eligibility confirms eligible active CPT (0 failures)
    SELECT COUNT(*) INTO v_cnt
      FROM fn_check_assignment_eligibility(v_dp_4, v_rp_l1_cpt)
     WHERE is_passed = FALSE;

    IF v_cnt = 0 THEN
        RAISE NOTICE 'T17 PASSED: fn_check_assignment_eligibility confirmed eligible crew 4 (0 failures).';
    ELSE
        RAISE EXCEPTION 'T17 FAILED: expected 0 eligibility failures, got %.', v_cnt;
    END IF;

    -- T18 (R10 Case 1): Aircraft substitution T737 -> T320 auto-flags T737-only pilot
    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990004, v_dp_4, v_rp_l1_cpt, 2, 'ACTIVE')
    RETURNING leg_assignment_id INTO v_asgn_4;

    UPDATE flight_legs SET aircraft_type_id = v_ac_2 WHERE flight_leg_id = v_leg_1;

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_4;
    IF v_st_1 = 'FLAGGED' THEN
        RAISE NOTICE 'T18 PASSED: trg_flight_legs_schedule_change_flag flagged unrated pilot on aircraft swap.';
    ELSE
        RAISE EXCEPTION 'T18 FAILED: expected FLAGGED, got %.', v_st_1;
    END IF;

    -- Restore aircraft_type_id back to T737 for remaining tests
    UPDATE flight_legs SET aircraft_type_id = v_ac_1 WHERE flight_leg_id = v_leg_1;

    -- T19 (R09): Chained swap v1 -> v2 -> v3 succeeds; duplicate APPROVED outgoing blocked
    INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status)
    VALUES (990007, v_crew_2, TIMESTAMPTZ '2026-12-10 06:00:00+02', TIMESTAMPTZ '2026-12-10 14:00:00+02', 'ACTIVE')
    RETURNING duty_period_id INTO v_dp_7;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990005, v_dp_7, v_rp_l1_fo, 1, 'SUPERSEDED') RETURNING leg_assignment_id INTO v_asgn_5;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990006, v_dp_4, v_rp_l1_fo, 2, 'SUPERSEDED') RETURNING leg_assignment_id INTO v_asgn_6;

    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990007, v_dp_7, v_rp_l1_fo, 3, 'ACTIVE') RETURNING leg_assignment_id INTO v_asgn_7;

    INSERT INTO roster_swaps (roster_swap_id, swap_ref, status) VALUES (990002, 'DDL-SWAP-CH1', 'APPROVED') RETURNING roster_swap_id INTO v_swap_c1;
    INSERT INTO roster_swaps (roster_swap_id, swap_ref, status) VALUES (990003, 'DDL-SWAP-CH2', 'APPROVED') RETURNING roster_swap_id INTO v_swap_c2;
    INSERT INTO roster_swaps (roster_swap_id, swap_ref, status) VALUES (990004, 'DDL-SWAP-DUP', 'PENDING')  RETURNING roster_swap_id INTO v_swap_dup;

    INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
    VALUES (990002, v_swap_c1, v_asgn_5, v_asgn_6) RETURNING swap_item_id INTO v_si_c1;

    INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
    VALUES (990003, v_swap_c2, v_asgn_6, v_asgn_7);

    INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
    VALUES (990119, v_swap_dup, v_asgn_5, v_asgn_3);

    BEGIN
        UPDATE roster_swaps SET status = 'APPROVED' WHERE roster_swap_id = v_swap_dup;
        RAISE EXCEPTION 'T19 FAILED: duplicate APPROVED outgoing swap accepted.';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'T19 PASSED: chained swap v1->v2->v3 succeeded and duplicate APPROVED outgoing blocked.';
    END;

    -- T20 (R10 Case 2): Retiming Leg 1 outside Duty 7 window auto-flags qualified ACTIVE assignment v_asgn_7
    UPDATE flight_legs
       SET sched_dep_ts = TIMESTAMPTZ '2026-12-10 13:00:00+02',
           sched_arr_ts = TIMESTAMPTZ '2026-12-10 14:30:00+02'
     WHERE flight_leg_id = v_leg_1;

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_7;
    IF v_st_1 = 'FLAGGED' THEN
        RAISE NOTICE 'T20 PASSED: trg_flight_legs_schedule_change_flag Case 2 flagged retimed leg outside duty.';
    ELSE
        RAISE EXCEPTION 'T20 FAILED: expected FLAGGED after leg retime, got %.', v_st_1;
    END IF;

    -- T21 (R06/R10): Shrinking duty period auto-flags ACTIVE leg assignment (Leg 2 on Duty 4)
    INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status)
    VALUES (990008, v_dp_4, v_rp_l2_cpt, 1, 'ACTIVE')
    RETURNING leg_assignment_id INTO v_asgn_8;

    UPDATE duty_periods
       SET release_ts = TIMESTAMPTZ '2026-12-10 11:00:00+02'
     WHERE duty_period_id = v_dp_4;

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_8;
    IF v_st_1 = 'FLAGGED' THEN
        RAISE NOTICE 'T21 PASSED: trg_duty_periods_window_change_flag flagged ACTIVE leg after duty shrink.';
    ELSE
        RAISE EXCEPTION 'T21 FAILED: expected FLAGGED after duty shrink, got %.', v_st_1;
    END IF;

    -- Restore Duty 4 release_ts & re-activate v_asgn_8 for T22 credential revocation test
    UPDATE duty_periods SET release_ts = TIMESTAMPTZ '2026-12-10 14:00:00+02' WHERE duty_period_id = v_dp_4;
    UPDATE leg_assignments SET status = 'ACTIVE' WHERE leg_assignment_id = v_asgn_8;

    -- T22 (R10 Credential Change + Revocation CHECK):
    BEGIN
        UPDATE crew_qualifications SET status = 'REVOKED', revoked_ts = NULL WHERE crew_qualification_id = v_cq_tr4;
        RAISE EXCEPTION 'T22a FAILED: REVOKED without revoked_ts accepted.';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    UPDATE crew_qualifications
       SET status = 'REVOKED', revoked_ts = TIMESTAMPTZ '2026-12-09 12:00:00+02'
     WHERE crew_qualification_id = v_cq_tr4;

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_8;
    IF v_st_1 <> 'FLAGGED' THEN
        RAISE EXCEPTION 'T22b FAILED: expected FLAGGED after type rating revocation, got %.', v_st_1;
    END IF;

    -- T22c: Deleting a crew member's sole ACTIVE type rating also auto-flags future ACTIVE assignments
    UPDATE crew_qualifications
       SET status = 'ACTIVE', revoked_ts = NULL
     WHERE crew_qualification_id = v_cq_tr4;
    UPDATE leg_assignments SET status = 'ACTIVE' WHERE leg_assignment_id = v_asgn_8;

    DELETE FROM crew_qualifications WHERE crew_qualification_id = v_cq_tr4;

    SELECT status INTO v_st_1 FROM leg_assignments WHERE leg_assignment_id = v_asgn_8;
    IF v_st_1 = 'FLAGGED' THEN
        RAISE NOTICE 'T22 PASSED: ck_crew_qualifications_revocation & trg_crew_qualifications_change_flag (UPDATE + DELETE) verified.';
    ELSE
        RAISE EXCEPTION 'T22c FAILED: expected FLAGGED after type rating deletion, got %.', v_st_1;
    END IF;

    -- T23 (R09 Hardening): zero-item approval, self-swap CHECK, APPROVED immutability (DELETE/UPDATE/downgrade)
    INSERT INTO roster_swaps (roster_swap_id, swap_ref, status)
    VALUES (990005, 'DDL-SWAP-EMPTY', 'PENDING') RETURNING roster_swap_id INTO v_swap_empty;

    BEGIN
        UPDATE roster_swaps SET status = 'APPROVED' WHERE roster_swap_id = v_swap_empty;
        RAISE EXCEPTION 'T23a FAILED: approving empty swap accepted.';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    BEGIN
        INSERT INTO swap_items (swap_item_id, roster_swap_id, outgoing_assignment_id, replacement_assignment_id)
        VALUES (990123, v_swap_empty, v_asgn_1, v_asgn_1);
        RAISE EXCEPTION 'T23b FAILED: self-swap accepted.';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    BEGIN
        DELETE FROM swap_items WHERE swap_item_id = v_si_c1;
        RAISE EXCEPTION 'T23c FAILED: deleting swap_item from APPROVED swap accepted.';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    BEGIN
        UPDATE roster_swaps SET status = 'CANCELLED' WHERE roster_swap_id = v_swap_c1;
        RAISE EXCEPTION 'T23d FAILED: downgrading APPROVED roster_swap to CANCELLED accepted.';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    BEGIN
        UPDATE swap_items SET replacement_assignment_id = v_asgn_3 WHERE swap_item_id = v_si_c1;
        RAISE EXCEPTION 'T23e FAILED: mutating APPROVED swap_item replacement_assignment_id accepted.';
    EXCEPTION WHEN check_violation THEN
        RAISE NOTICE 'T23 PASSED: empty swap approval, self-swap, and APPROVED swap immutability (DELETE/downgrade/UPDATE) all blocked.';
    END;

    -- T24 (Referential Actions): ON DELETE RESTRICT on crew & ON DELETE CASCADE on unstaffed draft flight
    BEGIN
        DELETE FROM crew_members WHERE crew_member_id = v_crew_1;
        RAISE EXCEPTION 'T24a FAILED: deleting crew member with duties/quals accepted.';
    -- ON DELETE RESTRICT raises SQLSTATE 23001 (restrict_violation), not 23503.
    EXCEPTION WHEN restrict_violation THEN NULL;
    END;

    INSERT INTO flights (flight_id, carrier_code, flight_no, operating_date, occurrence_no)
    VALUES (990002, 'ZZ', '9999', DATE '2026-12-20', 1) RETURNING flight_id INTO v_fl_draft;

    INSERT INTO flight_legs (
        flight_leg_id, flight_id, leg_seq, dep_airport_id, arr_airport_id, aircraft_type_id,
        sched_dep_ts, sched_arr_ts, leg_status
    ) VALUES (
        990003, v_fl_draft, 1, v_ap_1, v_ap_3, v_ac_1,
        TIMESTAMPTZ '2026-12-20 08:00:00+02', TIMESTAMPTZ '2026-12-20 10:00:00+02', 'DRAFT'
    ) RETURNING flight_leg_id INTO v_leg_draft;

    INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count)
    VALUES (990004, v_leg_draft, v_pos_cpt, 1);

    DELETE FROM flights WHERE flight_id = v_fl_draft;

    SELECT COUNT(*) INTO v_cnt FROM required_positions WHERE flight_leg_id = v_leg_draft;
    IF v_cnt = 0 THEN
        RAISE NOTICE 'T24 PASSED: ON DELETE RESTRICT protected crew audit & ON DELETE CASCADE cleaned draft flight.';
    ELSE
        RAISE EXCEPTION 'T24b FAILED: expected 0 cascaded required_positions, got %.', v_cnt;
    END IF;
END;
$$;

ROLLBACK;

-- ============================================================================
-- IDEA 3: LEGAL TO FLY — AIRLINE CREW ROSTERING DATABASE
-- File: sql/02_seed_data.sql
-- Author: Ahmed Sabry Hamza Heikal (ID: 931230030) — Test Data Curation & Edge-Case Seeding Lead
-- Schema alignment: adapted to the 17-table Gate 2 schema (01_schema.sql)
--                  with identical edge-case coverage.
-- Target RDBMS: PostgreSQL 15+
-- Execution:   psql -v ON_ERROR_STOP=1 -U postgres -d airline_roster_db -f airline-roster-db/sql/02_seed_data.sql
-- Description: Idempotent DML seed script populating realistic rows across all 17
--              tables together with deliberately engineered regulatory boundary
--              cases:
--                * <12h rest before leg L3 (crew 7: 2.5h rest after Leg 2)
--                * qualification expiring within 30 days + assignment after expiry
--                  (crew 2 MED-CL1, crew 6 TR-B77W, crew 17 SEP-GEN)
--                * flight legs with unfilled required positions (L3, L4, L6, L9,
--                  L13, L16, L19, L20)
--                * chained roster swaps (assignment 1 -> 2 -> 3 on Leg 1 CPT)
--                * home-base departure/return mismatches (crews 4, 10, 14)
--                * sick call auto-flagging a future assignment (crew 15 -> Leg 6)
--                * overlapping credential renewals, revoked credential, inactive crew
--                * monthly cumulative duty-hour violations (crews 18 and 19 > 100h)
-- Reference anchor date for time-relative queries: 2026-12-12 (roster freeze).
-- ============================================================================

BEGIN;

SET LOCAL TIME ZONE 'UTC';

-- Clear existing data in a single cascading statement (idempotent teardown).
TRUNCATE TABLE
    swap_items,
    roster_swaps,
    absences,
    leg_assignments,
    duty_periods,
    required_positions,
    flight_legs,
    flights,
    crew_qualifications,
    qualification_types,
    aircraft_types,
    rank_position_eligibilities,
    crew_positions,
    crew_members,
    bases,
    airports,
    ranks
RESTART IDENTITY CASCADE;

-- ============================================================================
-- TIER 1 — TABLES WITH ZERO FOREIGN KEYS
-- ============================================================================

-- 1. RANKS (9 operational grades)
INSERT INTO ranks (rank_id, rank_code, rank_name) VALUES
(1, 'CPT', 'Captain'),
(2, 'SFO', 'Senior First Officer'),
(3, 'FO',  'First Officer'),
(4, 'SO',  'Second Officer'),
(5, 'PUR', 'Cabin Purser'),
(6, 'SCC', 'Senior Cabin Crew'),
(7, 'SFA', 'Senior Flight Attendant'),
(8, 'FAS', 'Flight Attendant Supervisor'),
(9, 'FA',  'Flight Attendant');

-- 2. AIRPORTS (15 global airports with IANA time zones)
INSERT INTO airports (airport_id, airport_code, airport_name, timezone_name) VALUES
(1,  'CAI', 'Cairo International Airport',           'Africa/Cairo'),
(2,  'DXB', 'Dubai International Airport',           'Asia/Dubai'),
(3,  'LHR', 'London Heathrow Airport',               'Europe/London'),
(4,  'CDG', 'Paris Charles de Gaulle Airport',       'Europe/Paris'),
(5,  'JFK', 'John F. Kennedy International Airport', 'America/New_York'),
(6,  'JED', 'King Abdulaziz International Airport',  'Asia/Riyadh'),
(7,  'RUH', 'King Khalid International Airport',     'Asia/Riyadh'),
(8,  'FRA', 'Frankfurt am Main Airport',             'Europe/Berlin'),
(9,  'IST', 'Istanbul Airport',                      'Europe/Istanbul'),
(10, 'AMM', 'Queen Alia International Airport',      'Asia/Amman'),
(11, 'KWI', 'Kuwait International Airport',          'Asia/Kuwait'),
(12, 'DOH', 'Hamad International Airport',           'Asia/Qatar'),
(13, 'FCO', 'Leonardo da Vinci-Fiumicino Airport',   'Europe/Rome'),
(14, 'MAD', 'Adolfo Suarez Madrid-Barajas Airport',  'Europe/Madrid'),
(15, 'HND', 'Tokyo Haneda International Airport',    'Asia/Tokyo');

-- 3. CREW POSITIONS (10 assignable onboard roles)
INSERT INTO crew_positions (crew_position_id, position_code, position_name, requires_type_rating) VALUES
(1,  'CPT', 'Captain',                 TRUE),
(2,  'SFO', 'Senior First Officer',    TRUE),
(3,  'FO',  'First Officer',           TRUE),
(4,  'SO',  'Second Officer',          TRUE),
(5,  'PUR', 'Cabin Purser',            FALSE),
(6,  'SCC', 'Senior Cabin Crew',       FALSE),
(7,  'SFA', 'Senior Flight Attendant', FALSE),
(8,  'FA',  'Flight Attendant',        FALSE),
(9,  'ACM', 'Additional Crew Member',  FALSE);

-- 4. AIRCRAFT TYPES (15 fleet variants)
INSERT INTO aircraft_types (aircraft_type_id, type_code, family) VALUES
(1,  'B77W', 'Boeing 777'),
(2,  'B789', 'Boeing 787'),
(3,  'B788', 'Boeing 787'),
(4,  'B738', 'Boeing 737'),
(5,  'B38M', 'Boeing 737 MAX'),
(6,  'A320', 'Airbus A320'),
(7,  'A20N', 'Airbus A320neo'),
(8,  'A321', 'Airbus A321'),
(9,  'A21N', 'Airbus A321neo'),
(10, 'A332', 'Airbus A330'),
(11, 'A333', 'Airbus A330'),
(12, 'A359', 'Airbus A350'),
(13, 'E190', 'Embraer E190'),
(14, 'BCS3', 'Airbus A220'),
(15, 'AT76', 'ATR 72');

-- 5. FLIGHTS (17 dated flight occurrences; four contain two legs)
INSERT INTO flights (flight_id, carrier_code, flight_no, operating_date, occurrence_no) VALUES
(1,  'MS', '777', DATE '2026-12-12', 1),
(2,  'MS', '985', DATE '2026-12-13', 1),
(3,  'MS', '910', DATE '2026-12-13', 1),
(4,  'MS', '799', DATE '2026-12-14', 1),
(5,  'MS', '661', DATE '2026-12-15', 1),
(6,  'MS', '731', DATE '2026-12-15', 1),
(7,  'MS', '755', DATE '2026-12-16', 1),
(8,  'MS', '778', DATE '2026-12-16', 1),
(9,  'MS', '663', DATE '2026-12-17', 1),
(10, 'MS', '964', DATE '2026-12-18', 1),
(11, 'MS', '986', DATE '2026-12-18', 1),
(12, 'MS', '665', DATE '2026-12-19', 1),
(13, 'MS', '721', DATE '2026-12-20', 1),
(14, 'MS', '777', DATE '2026-12-22', 1),
(15, 'MS', '912', DATE '2026-12-25', 1),
(16, 'MS', '800', DATE '2026-12-29', 1),
(17, 'MS', '785', DATE '2026-12-23', 1);

-- ============================================================================
-- TIER 2 — DEPENDS ON TIER 1
-- ============================================================================

-- 6. BASES (5 crew home bases)
INSERT INTO bases (base_id, base_code, airport_id) VALUES
(1, 'CAI', 1),
(2, 'DXB', 2),
(3, 'LHR', 3),
(4, 'JED', 6),
(5, 'FRA', 8);

-- 7. RANK POSITION ELIGIBILITIES (M:N resolution for R05 / Q10)
INSERT INTO rank_position_eligibilities (rank_id, crew_position_id) VALUES
(1, 1), (1, 2),          -- CPT may fill CPT or SFO
(2, 1), (2, 2), (2, 3),  -- SFO may fill CPT, SFO or FO
(3, 3),                  -- FO fills FO
(4, 4),                  -- SO fills SO
(5, 5), (5, 7),          -- PUR fills PUR or SFA
(6, 6),                  -- SCC fills SCC
(7, 7), (7, 8),          -- SFA fills SFA or FA
(8, 8),                  -- FAS fills FA
(9, 8);                  -- FA fills FA

-- 8. QUALIFICATION TYPES (15 credential categories)
INSERT INTO qualification_types (qualification_type_id, qual_code, qual_name, qual_category, aircraft_type_id) VALUES
(1,  'TR-B77W',   'Boeing 777-300ER Type Rating',            'TYPE_RATING', 1),
(2,  'TR-B789',   'Boeing 787-9 Type Rating',                'TYPE_RATING', 2),
(3,  'TR-B738',   'Boeing 737-800 Type Rating',              'TYPE_RATING', 4),
(4,  'TR-A320',   'Airbus A320 Type Rating',                 'TYPE_RATING', 6),
(5,  'TR-A20N',   'Airbus A320neo Type Rating',              'TYPE_RATING', 7),
(6,  'TR-A333',   'Airbus A330-300 Type Rating',             'TYPE_RATING', 11),
(7,  'TR-A359',   'Airbus A350-900 Type Rating',             'TYPE_RATING', 12),
(8,  'TR-BCS3',   'Airbus A220-300 Type Rating',             'TYPE_RATING', 14),
(9,  'MED-CL1',   'Class 1 Medical Certificate',             'MEDICAL',     NULL),
(10, 'LANG-AR',   'Arabic Proficiency',                      'LANGUAGE',    NULL),
(11, 'LANG-EN',   'ICAO English Level 5+ Proficiency',       'LANGUAGE',    NULL),
(12, 'LANG-FR',   'French Route Speaker Qualification',      'LANGUAGE',    NULL),
(13, 'LANG-JP',   'Japanese Route Speaker Qualification',    'LANGUAGE',    NULL),
(14, 'SEP-GEN',   'Annual Safety & Emergency Procedures',    'SAFETY',      NULL),
(15, 'ETOPS-180', 'ETOPS 180-Min Overwater Certification',   'SAFETY',      NULL);

-- 9. FLIGHT LEGS (20 scheduled movements with UTC timestamps)
INSERT INTO flight_legs (flight_leg_id, flight_id, leg_seq, dep_airport_id, arr_airport_id,
                         aircraft_type_id, sched_dep_ts, sched_arr_ts, leg_status) VALUES
(1,  1,  1, 1, 3, 1,  TIMESTAMPTZ '2026-12-12 08:00:00+00', TIMESTAMPTZ '2026-12-12 13:30:00+00', 'PUBLISHED'),
(2,  2,  1, 1, 3, 1,  TIMESTAMPTZ '2026-12-13 01:00:00+00', TIMESTAMPTZ '2026-12-13 06:30:00+00', 'PUBLISHED'),
(3,  2,  2, 3, 5, 1,  TIMESTAMPTZ '2026-12-13 10:00:00+00', TIMESTAMPTZ '2026-12-13 18:00:00+00', 'PUBLISHED'),
(4,  3,  1, 1, 2, 1,  TIMESTAMPTZ '2026-12-13 14:00:00+00', TIMESTAMPTZ '2026-12-13 17:30:00+00', 'PUBLISHED'),
(5,  3,  2, 2, 1, 1,  TIMESTAMPTZ '2026-12-13 20:00:00+00', TIMESTAMPTZ '2026-12-13 23:30:00+00', 'PUBLISHED'),
(6,  4,  1, 1, 4, 1,  TIMESTAMPTZ '2026-12-14 09:00:00+00', TIMESTAMPTZ '2026-12-14 14:00:00+00', 'PUBLISHED'),
(7,  4,  2, 4, 1, 1,  TIMESTAMPTZ '2026-12-14 16:00:00+00', TIMESTAMPTZ '2026-12-14 21:00:00+00', 'PUBLISHED'),
(8,  5,  1, 1, 6, 6,  TIMESTAMPTZ '2026-12-15 06:00:00+00', TIMESTAMPTZ '2026-12-15 08:15:00+00', 'PUBLISHED'),
(9,  6,  1, 1, 9, 11, TIMESTAMPTZ '2026-12-15 11:00:00+00', TIMESTAMPTZ '2026-12-15 13:30:00+00', 'PUBLISHED'),
(10, 7,  1, 1, 13, 2, TIMESTAMPTZ '2026-12-16 09:30:00+00', TIMESTAMPTZ '2026-12-16 13:00:00+00', 'PUBLISHED'),
(11, 8,  1, 3, 1, 1,  TIMESTAMPTZ '2026-12-16 14:00:00+00', TIMESTAMPTZ '2026-12-16 19:00:00+00', 'PUBLISHED'),
(12, 9,  1, 1, 6, 6,  TIMESTAMPTZ '2026-12-17 07:00:00+00', TIMESTAMPTZ '2026-12-17 09:15:00+00', 'PUBLISHED'),
(13, 10, 1, 1, 15, 1, TIMESTAMPTZ '2026-12-18 01:00:00+00', TIMESTAMPTZ '2026-12-18 12:30:00+00', 'PUBLISHED'),
(14, 11, 1, 5, 1, 1,  TIMESTAMPTZ '2026-12-18 22:00:00+00', TIMESTAMPTZ '2026-12-19 08:30:00+00', 'PUBLISHED'),
(15, 12, 1, 1, 2, 2,  TIMESTAMPTZ '2026-12-19 11:00:00+00', TIMESTAMPTZ '2026-12-19 14:30:00+00', 'PUBLISHED'),
(16, 13, 1, 1, 8, 11, TIMESTAMPTZ '2026-12-20 08:00:00+00', TIMESTAMPTZ '2026-12-20 12:30:00+00', 'DRAFT'),
(17, 14, 1, 1, 3, 1,  TIMESTAMPTZ '2026-12-22 08:00:00+00', TIMESTAMPTZ '2026-12-22 13:30:00+00', 'PUBLISHED'),
(18, 15, 1, 1, 2, 1,  TIMESTAMPTZ '2026-12-25 10:00:00+00', TIMESTAMPTZ '2026-12-25 13:30:00+00', 'PUBLISHED'),
(19, 16, 1, 1, 4, 1,  TIMESTAMPTZ '2026-12-29 09:00:00+00', TIMESTAMPTZ '2026-12-29 14:00:00+00', 'PUBLISHED'),
(20, 17, 1, 1, 10, 6, TIMESTAMPTZ '2026-12-23 07:00:00+00', TIMESTAMPTZ '2026-12-23 10:00:00+00', 'DRAFT');

-- ============================================================================
-- TIER 3 — DEPENDS ON TIER 2
-- ============================================================================

-- 10. CREW MEMBERS (20 crew; crew 20 is inactive)
INSERT INTO crew_members (crew_member_id, employee_no, full_name, rank_id, home_base_id, is_active) VALUES
(1,  'EMP-1001', 'Capt. Tarek El-Mansoury', 1, 1, TRUE),
(2,  'EMP-1002', 'Capt. Hany Abdel-Rahman', 1, 1, TRUE),
(3,  'EMP-1003', 'Capt. Nadia El-Shazly',   1, 1, TRUE),
(4,  'EMP-1004', 'Capt. Karim Zaki',        1, 2, TRUE),
(5,  'EMP-1005', 'Capt. Mahmoud Badawi',    1, 1, TRUE),
(6,  'EMP-2001', 'FO. Omar Farouk',         3, 1, TRUE),
(7,  'EMP-2002', 'FO. Youssef Nabil',       3, 1, TRUE),
(8,  'EMP-2003', 'FO. Salma Hegazy',        3, 1, TRUE),
(9,  'EMP-2004', 'FO. Rami Tadros',         3, 1, TRUE),
(10, 'EMP-2005', 'FO. Layla Mansour',       3, 3, TRUE),
(11, 'EMP-3001', 'Purser Mona El-Kholy',    5, 1, TRUE),
(12, 'EMP-3002', 'Purser Dina Gamal',       5, 1, TRUE),
(13, 'EMP-3003', 'Purser Sherif Lotfy',     5, 1, TRUE),
(14, 'EMP-3004', 'Purser Rania Iskandar',   5, 2, TRUE),
(15, 'EMP-4001', 'FA. Nourhan Adel',        9, 1, TRUE),
(16, 'EMP-4002', 'FA. Mariam Samir',        9, 1, TRUE),
(17, 'EMP-4003', 'FA. Khaled Mostafa',      9, 1, TRUE),
(18, 'EMP-4004', 'FA. Yasmin Fouad',        9, 1, TRUE),
(19, 'EMP-4005', 'FA. Amr El-Din',          9, 1, TRUE),
(20, 'EMP-4006', 'FA. Habiba El-Sayed',     9, 4, FALSE);

-- 11. REQUIRED POSITIONS (80 staffing slots: 4 per leg — CPT, FO, PUR, FA)
-- IDs: leg L -> 4*L-3 (CPT), 4*L-2 (FO), 4*L-1 (PUR), 4*L (FA)
INSERT INTO required_positions (required_position_id, flight_leg_id, crew_position_id, min_count) VALUES
(1,  1,  1, 1), (2,  1,  3, 1), (3,  1,  5, 1), (4, 1, 8, 2),
(5,  2,  1, 1), (6,  2,  3, 1), (7,  2,  5, 1), (8, 2, 8, 2),
(9,  3,  1, 1), (10, 3,  3, 1), (11, 3,  5, 1), (12, 3, 8, 2),
(13, 4,  1, 1), (14, 4,  3, 1), (15, 4,  5, 1), (16, 4, 8, 2),
(17, 5,  1, 1), (18, 5,  3, 1), (19, 5,  5, 1), (20, 5, 8, 1),
(21, 6,  1, 1), (22, 6,  3, 1), (23, 6,  5, 1), (24, 6, 8, 2),
(25, 7,  1, 1), (26, 7,  3, 1), (27, 7,  5, 1), (28, 7, 8, 1),
(29, 8,  1, 1), (30, 8,  3, 1), (31, 8,  5, 1), (32, 8, 8, 1),
(33, 9,  1, 1), (34, 9,  3, 1), (35, 9,  5, 1), (36, 9, 8, 2),
(37, 10, 1, 1), (38, 10, 3, 1), (39, 10, 5, 1), (40, 10, 8, 1),
(41, 11, 1, 1), (42, 11, 3, 1), (43, 11, 5, 1), (44, 11, 8, 2),
(45, 12, 1, 1), (46, 12, 3, 1), (47, 12, 5, 1), (48, 12, 8, 1),
(49, 13, 1, 1), (50, 13, 3, 1), (51, 13, 5, 1), (52, 13, 8, 2),
(53, 14, 1, 1), (54, 14, 3, 1), (55, 14, 5, 1), (56, 14, 8, 2),
(57, 15, 1, 1), (58, 15, 3, 1), (59, 15, 5, 1), (60, 15, 8, 1),
(61, 16, 1, 1), (62, 16, 3, 1), (63, 16, 5, 1), (64, 16, 8, 2),
(65, 17, 1, 1), (66, 17, 3, 1), (67, 17, 5, 1), (68, 17, 8, 2),
(69, 18, 1, 1), (70, 18, 3, 1), (71, 18, 5, 1), (72, 18, 8, 1),
(73, 19, 1, 1), (74, 19, 3, 1), (75, 19, 5, 1), (76, 19, 8, 2),
(77, 20, 1, 1), (78, 20, 3, 1), (79, 20, 5, 1), (80, 20, 8, 1);

-- ============================================================================
-- TIER 4 — DEPENDS ON TIER 3
-- ============================================================================

-- 12. CREW QUALIFICATIONS (59 credential records)
-- Edge cases:
--   * Crew 1 TR-B77W and Crew 3 MED-CL1 hold overlapping active renewals (Q9)
--   * Crew 2 MED-CL1 expires 2026-12-18 (within 30d of anchor 2026-12-12) and is
--     assigned to leg 17 on 2026-12-22 (after expiry) -> Q3
--   * Crew 6 TR-B77W expires 2026-12-20, assigned to leg 18 on 2026-12-25 -> Q3
--   * Crew 17 SEP-GEN expires 2026-12-28, assigned to leg 19 on 2026-12-29 -> Q3
--   * Crew 19 LANG-FR is REVOKED (revoked_ts populated)
INSERT INTO crew_qualifications
    (crew_member_id, qualification_type_id, issuer, issuance_ref, issue_date, expiry_date, proficiency_level, status, revoked_ts) VALUES
-- Crew 1: CPT, B77W (renewal overlap) + B789 + medical + Arabic
(1, 1,  'ECAA', 'CERT-001',  DATE '2022-05-01', DATE '2027-05-01', NULL, 'ACTIVE', NULL),
(1, 1,  'ECAA', 'CERT-001R', DATE '2026-06-01', DATE '2029-06-01', NULL, 'ACTIVE', NULL),
(1, 2,  'ECAA', 'CERT-002',  DATE '2023-06-01', DATE '2027-06-01', NULL, 'ACTIVE', NULL),
(1, 9,  'ECAA', 'MED-001',   DATE '2026-06-01', DATE '2027-06-01', NULL, 'ACTIVE', NULL),
(1, 10, 'ECAA', 'LNG-001',   DATE '2015-01-01', DATE '2035-01-01', 6,    'ACTIVE', NULL),
-- Crew 2: CPT, B77W + medical expiring within 30 days + English
(2, 1,  'ECAA', 'CERT-003',  DATE '2022-03-10', DATE '2027-03-10', NULL, 'ACTIVE', NULL),
(2, 9,  'ECAA', 'MED-002',   DATE '2025-12-18', DATE '2026-12-18', NULL, 'ACTIVE', NULL),
(2, 11, 'ECAA', 'LNG-002',   DATE '2024-01-10', DATE '2028-01-10', 5,    'ACTIVE', NULL),
-- Crew 3: CPT, B77W + A320 + medical (overlapping renewal)
(3, 1,  'ECAA', 'CERT-004',  DATE '2024-01-15', DATE '2027-01-15', NULL, 'ACTIVE', NULL),
(3, 4,  'ECAA', 'CERT-005',  DATE '2021-09-01', DATE '2027-09-01', NULL, 'ACTIVE', NULL),
(3, 9,  'ECAA', 'MED-003',   DATE '2026-08-01', DATE '2027-08-01', NULL, 'ACTIVE', NULL),
(3, 9,  'ECAA', 'MED-003R',  DATE '2026-11-15', DATE '2028-11-15', NULL, 'ACTIVE', NULL),
-- Crew 4: CPT, DXB base, B77W + medical
(4, 1,  'GCAA', 'CERT-006',  DATE '2023-11-01', DATE '2027-11-01', NULL, 'ACTIVE', NULL),
(4, 9,  'GCAA', 'MED-004',   DATE '2026-07-10', DATE '2027-07-10', NULL, 'ACTIVE', NULL),
-- Crew 5: CPT, A333 + B789 + medical
(5, 6,  'ECAA', 'CERT-007',  DATE '2023-04-12', DATE '2027-04-12', NULL, 'ACTIVE', NULL),
(5, 2,  'ECAA', 'CERT-008',  DATE '2024-02-20', DATE '2027-02-20', NULL, 'ACTIVE', NULL),
(5, 9,  'ECAA', 'MED-005',   DATE '2026-05-15', DATE '2027-05-15', NULL, 'ACTIVE', NULL),
-- Crew 6: FO, B77W rating expiring within 30 days + medical
(6, 1,  'ECAA', 'CERT-009',  DATE '2025-12-20', DATE '2026-12-20', NULL, 'ACTIVE', NULL),
(6, 9,  'ECAA', 'MED-006',   DATE '2026-09-01', DATE '2027-09-01', NULL, 'ACTIVE', NULL),
-- Crew 7: FO, B77W + B789 + medical (only 2.5h rest before leg 3)
(7, 1,  'ECAA', 'CERT-010',  DATE '2024-04-01', DATE '2027-04-01', NULL, 'ACTIVE', NULL),
(7, 2,  'ECAA', 'CERT-011',  DATE '2024-08-01', DATE '2027-08-01', NULL, 'ACTIVE', NULL),
(7, 9,  'ECAA', 'MED-007',   DATE '2026-05-01', DATE '2027-05-01', NULL, 'ACTIVE', NULL),
-- Crew 8: FO, B77W + A333 + medical
(8, 1,  'ECAA', 'CERT-012',  DATE '2024-02-01', DATE '2027-02-01', NULL, 'ACTIVE', NULL),
(8, 6,  'ECAA', 'CERT-013',  DATE '2024-03-01', DATE '2027-03-01', NULL, 'ACTIVE', NULL),
(8, 9,  'ECAA', 'MED-008',   DATE '2026-04-01', DATE '2027-04-01', NULL, 'ACTIVE', NULL),
-- Crew 9: FO, A320 only + medical (NOT qualified for B77W)
(9, 4,  'ECAA', 'CERT-014',  DATE '2024-06-01', DATE '2027-06-01', NULL, 'ACTIVE', NULL),
(9, 9,  'ECAA', 'MED-009',   DATE '2026-06-01', DATE '2027-06-01', NULL, 'ACTIVE', NULL),
-- Crew 10: FO, LHR base, B77W + medical + English
(10, 1, 'CAA',  'CERT-015',  DATE '2024-07-15', DATE '2027-07-15', NULL, 'ACTIVE', NULL),
(10, 9, 'CAA',  'MED-010',   DATE '2026-07-15', DATE '2027-07-15', NULL, 'ACTIVE', NULL),
(10, 11,'CAA',  'LNG-003',   DATE '2024-01-01', DATE '2029-01-01', 5,    'ACTIVE', NULL),
-- Crew 11: PUR, medical + French + Arabic + SEP
(11, 9,  'ECAA', 'MED-011',  DATE '2026-03-01', DATE '2027-03-01', NULL, 'ACTIVE', NULL),
(11, 12, 'ECAA', 'LNG-004',  DATE '2020-01-01', DATE '2030-01-01', 5,    'ACTIVE', NULL),
(11, 10, 'ECAA', 'LNG-005',  DATE '2015-01-01', DATE '2035-01-01', 6,    'ACTIVE', NULL),
(11, 14, 'ECAA', 'SEP-001',  DATE '2026-01-10', DATE '2027-01-10', NULL, 'ACTIVE', NULL),
-- Crew 12: PUR
(12, 9,  'ECAA', 'MED-012',  DATE '2026-05-01', DATE '2027-05-01', NULL, 'ACTIVE', NULL),
(12, 14, 'ECAA', 'SEP-002',  DATE '2026-02-01', DATE '2027-02-01', NULL, 'ACTIVE', NULL),
-- Crew 13: PUR
(13, 9,  'ECAA', 'MED-013',  DATE '2026-07-01', DATE '2027-07-01', NULL, 'ACTIVE', NULL),
(13, 10, 'ECAA', 'LNG-006',  DATE '2016-01-01', DATE '2036-01-01', 6,    'ACTIVE', NULL),
(13, 14, 'ECAA', 'SEP-003',  DATE '2026-03-01', DATE '2027-03-01', NULL, 'ACTIVE', NULL),
-- Crew 14: PUR, DXB base, French level 4
(14, 9,  'GCAA', 'MED-014',  DATE '2026-08-10', DATE '2027-08-10', NULL, 'ACTIVE', NULL),
(14, 14, 'GCAA', 'SEP-004',  DATE '2026-04-01', DATE '2027-04-01', NULL, 'ACTIVE', NULL),
(14, 12, 'GCAA', 'LNG-007',  DATE '2021-01-01', DATE '2031-01-01', 4,    'ACTIVE', NULL),
-- Crew 15: FA, French speaker + medical + SEP
(15, 9,  'ECAA', 'MED-015',  DATE '2026-02-15', DATE '2027-02-15', NULL, 'ACTIVE', NULL),
(15, 12, 'ECAA', 'LNG-008',  DATE '2022-01-01', DATE '2032-01-01', 5,    'ACTIVE', NULL),
(15, 14, 'ECAA', 'SEP-005',  DATE '2026-01-15', DATE '2027-01-15', NULL, 'ACTIVE', NULL),
-- Crew 16: FA
(16, 9,  'ECAA', 'MED-016',  DATE '2026-03-20', DATE '2027-03-20', NULL, 'ACTIVE', NULL),
(16, 14, 'ECAA', 'SEP-006',  DATE '2026-02-15', DATE '2027-02-15', NULL, 'ACTIVE', NULL),
(16, 11, 'ECAA', 'LNG-009',  DATE '2023-01-01', DATE '2029-01-01', 4,    'ACTIVE', NULL),
-- Crew 17: FA, SEP-GEN expiring within 30 days
(17, 9,  'ECAA', 'MED-017',  DATE '2026-04-10', DATE '2027-04-10', NULL, 'ACTIVE', NULL),
(17, 14, 'ECAA', 'SEP-007',  DATE '2025-12-28', DATE '2026-12-28', NULL, 'ACTIVE', NULL),
-- Crew 18: FA
(18, 9,  'ECAA', 'MED-018',  DATE '2026-09-01', DATE '2027-09-01', NULL, 'ACTIVE', NULL),
(18, 14, 'ECAA', 'SEP-008',  DATE '2026-05-01', DATE '2027-05-01', NULL, 'ACTIVE', NULL),
(18, 13, 'ECAA', 'LNG-010',  DATE '2024-01-01', DATE '2030-01-01', 4,    'ACTIVE', NULL),
-- Crew 19: FA, revoked French credential (Q9 revocation history)
(19, 9,  'ECAA', 'MED-019',  DATE '2026-10-01', DATE '2027-10-01', NULL, 'ACTIVE', NULL),
(19, 14, 'ECAA', 'SEP-009',  DATE '2026-06-01', DATE '2027-06-01', NULL, 'ACTIVE', NULL),
(19, 12, 'ECAA', 'LNG-011',  DATE '2021-06-01', DATE '2028-06-01', 4,    'REVOKED', TIMESTAMPTZ '2026-12-01 10:00:00+00'),
-- Crew 20: inactive FA
(20, 9,  'ECAA', 'MED-020',  DATE '2026-11-01', DATE '2027-11-01', NULL, 'ACTIVE', NULL),
(20, 14, 'ECAA', 'SEP-010',  DATE '2026-03-01', DATE '2027-03-01', NULL, 'ACTIVE', NULL),
(20, 11, 'ECAA', 'LNG-012',  DATE '2024-01-01', DATE '2030-01-01', 5,    'ACTIVE', NULL);

-- 13. DUTY PERIODS (84 report-to-release windows; no unintended overlaps)
-- Edge cases:
--   * Duty 72 (crew 4) and duty 1 (crew 1) belong to superseded swap versions
--   * Duties 73-77 (crew 19) and 78-84 (crew 18) push monthly hours over 100h
--   * Duty 12 is CANCELLED and therefore excluded from overlap/rest rules
INSERT INTO duty_periods (duty_period_id, crew_member_id, report_ts, release_ts, status) VALUES
-- Leg 1 (2026-12-12 08:00-13:30)
(1,  1,  TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(2,  6,  TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(3,  11, TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(4,  15, TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(5,  16, TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(6,  3,  TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
(72, 4,  TIMESTAMPTZ '2026-12-12 06:30:00+00', TIMESTAMPTZ '2026-12-12 14:30:00+00', 'ACTIVE'),
-- Leg 2 (2026-12-13 01:00-06:30) — crew 7's prior duty before leg 3
(7,  2,  TIMESTAMPTZ '2026-12-12 23:30:00+00', TIMESTAMPTZ '2026-12-13 07:30:00+00', 'ACTIVE'),
(8,  7,  TIMESTAMPTZ '2026-12-12 23:30:00+00', TIMESTAMPTZ '2026-12-13 07:30:00+00', 'ACTIVE'),
(9,  12, TIMESTAMPTZ '2026-12-12 23:30:00+00', TIMESTAMPTZ '2026-12-13 07:30:00+00', 'ACTIVE'),
(10, 19, TIMESTAMPTZ '2026-12-12 23:30:00+00', TIMESTAMPTZ '2026-12-13 07:30:00+00', 'ACTIVE'),
(11, 18, TIMESTAMPTZ '2026-12-12 23:30:00+00', TIMESTAMPTZ '2026-12-13 07:30:00+00', 'ACTIVE'),
(12, 20, TIMESTAMPTZ '2026-12-13 10:00:00+00', TIMESTAMPTZ '2026-12-13 18:00:00+00', 'CANCELLED'),
-- Leg 3 (2026-12-13 10:00-18:00)
(13, 13, TIMESTAMPTZ '2026-12-13 08:30:00+00', TIMESTAMPTZ '2026-12-13 19:00:00+00', 'ACTIVE'),
(14, 16, TIMESTAMPTZ '2026-12-13 08:30:00+00', TIMESTAMPTZ '2026-12-13 19:00:00+00', 'ACTIVE'),
(15, 4,  TIMESTAMPTZ '2026-12-13 08:30:00+00', TIMESTAMPTZ '2026-12-13 19:00:00+00', 'ACTIVE'),
-- Legs 4 & 5 (2026-12-13 14:00-23:30)
(16, 3,  TIMESTAMPTZ '2026-12-13 12:30:00+00', TIMESTAMPTZ '2026-12-14 00:30:00+00', 'ACTIVE'),
(17, 10, TIMESTAMPTZ '2026-12-13 12:30:00+00', TIMESTAMPTZ '2026-12-14 00:30:00+00', 'ACTIVE'),
(18, 11, TIMESTAMPTZ '2026-12-13 12:30:00+00', TIMESTAMPTZ '2026-12-14 00:30:00+00', 'ACTIVE'),
(19, 17, TIMESTAMPTZ '2026-12-13 12:30:00+00', TIMESTAMPTZ '2026-12-14 00:30:00+00', 'ACTIVE'),
-- Legs 6 & 7 (2026-12-14 09:00-21:00)
(20, 1,  TIMESTAMPTZ '2026-12-14 07:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
(21, 8,  TIMESTAMPTZ '2026-12-14 07:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
(22, 12, TIMESTAMPTZ '2026-12-14 07:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
(23, 15, TIMESTAMPTZ '2026-12-14 07:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
(24, 16, TIMESTAMPTZ '2026-12-14 07:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
(25, 19, TIMESTAMPTZ '2026-12-14 14:30:00+00', TIMESTAMPTZ '2026-12-14 22:00:00+00', 'ACTIVE'),
-- Leg 8 (2026-12-15 06:00-08:15)
(26, 3,  TIMESTAMPTZ '2026-12-15 04:30:00+00', TIMESTAMPTZ '2026-12-15 09:15:00+00', 'ACTIVE'),
(27, 9,  TIMESTAMPTZ '2026-12-15 04:30:00+00', TIMESTAMPTZ '2026-12-15 09:15:00+00', 'ACTIVE'),
(28, 13, TIMESTAMPTZ '2026-12-15 04:30:00+00', TIMESTAMPTZ '2026-12-15 09:15:00+00', 'ACTIVE'),
(29, 18, TIMESTAMPTZ '2026-12-15 04:30:00+00', TIMESTAMPTZ '2026-12-15 09:15:00+00', 'ACTIVE'),
-- Leg 9 (2026-12-15 11:00-13:30)
(30, 5,  TIMESTAMPTZ '2026-12-15 09:30:00+00', TIMESTAMPTZ '2026-12-15 14:30:00+00', 'ACTIVE'),
(31, 14, TIMESTAMPTZ '2026-12-15 09:30:00+00', TIMESTAMPTZ '2026-12-15 14:30:00+00', 'ACTIVE'),
(32, 17, TIMESTAMPTZ '2026-12-15 09:30:00+00', TIMESTAMPTZ '2026-12-15 14:30:00+00', 'ACTIVE'),
-- Leg 10 (2026-12-16 09:30-13:00)
(33, 1,  TIMESTAMPTZ '2026-12-16 08:00:00+00', TIMESTAMPTZ '2026-12-16 14:00:00+00', 'ACTIVE'),
(34, 7,  TIMESTAMPTZ '2026-12-16 08:00:00+00', TIMESTAMPTZ '2026-12-16 14:00:00+00', 'ACTIVE'),
(35, 11, TIMESTAMPTZ '2026-12-16 08:00:00+00', TIMESTAMPTZ '2026-12-16 14:00:00+00', 'ACTIVE'),
(36, 16, TIMESTAMPTZ '2026-12-16 08:00:00+00', TIMESTAMPTZ '2026-12-16 14:00:00+00', 'ACTIVE'),
-- Leg 11 (2026-12-16 14:00-19:00)
(37, 4,  TIMESTAMPTZ '2026-12-16 12:30:00+00', TIMESTAMPTZ '2026-12-16 20:00:00+00', 'ACTIVE'),
(38, 10, TIMESTAMPTZ '2026-12-16 12:30:00+00', TIMESTAMPTZ '2026-12-16 20:00:00+00', 'ACTIVE'),
(39, 12, TIMESTAMPTZ '2026-12-16 12:30:00+00', TIMESTAMPTZ '2026-12-16 20:00:00+00', 'ACTIVE'),
(40, 18, TIMESTAMPTZ '2026-12-16 12:30:00+00', TIMESTAMPTZ '2026-12-16 20:00:00+00', 'ACTIVE'),
(41, 19, TIMESTAMPTZ '2026-12-16 12:30:00+00', TIMESTAMPTZ '2026-12-16 20:00:00+00', 'ACTIVE'),
-- Leg 12 (2026-12-17 07:00-09:15)
(42, 3,  TIMESTAMPTZ '2026-12-17 05:30:00+00', TIMESTAMPTZ '2026-12-17 10:15:00+00', 'ACTIVE'),
(43, 9,  TIMESTAMPTZ '2026-12-17 05:30:00+00', TIMESTAMPTZ '2026-12-17 10:15:00+00', 'ACTIVE'),
(44, 13, TIMESTAMPTZ '2026-12-17 05:30:00+00', TIMESTAMPTZ '2026-12-17 10:15:00+00', 'ACTIVE'),
(45, 17, TIMESTAMPTZ '2026-12-17 05:30:00+00', TIMESTAMPTZ '2026-12-17 10:15:00+00', 'ACTIVE'),
-- Leg 13 (2026-12-18 01:00-12:30)
(46, 1,  TIMESTAMPTZ '2026-12-17 23:00:00+00', TIMESTAMPTZ '2026-12-18 13:30:00+00', 'ACTIVE'),
(47, 8,  TIMESTAMPTZ '2026-12-17 23:00:00+00', TIMESTAMPTZ '2026-12-18 13:30:00+00', 'ACTIVE'),
(48, 11, TIMESTAMPTZ '2026-12-17 23:00:00+00', TIMESTAMPTZ '2026-12-18 13:30:00+00', 'ACTIVE'),
-- Leg 14 (2026-12-18 22:00 - 2026-12-19 08:30)
(49, 4,  TIMESTAMPTZ '2026-12-18 20:30:00+00', TIMESTAMPTZ '2026-12-19 09:30:00+00', 'ACTIVE'),
(50, 10, TIMESTAMPTZ '2026-12-18 20:30:00+00', TIMESTAMPTZ '2026-12-19 09:30:00+00', 'ACTIVE'),
(51, 14, TIMESTAMPTZ '2026-12-18 20:30:00+00', TIMESTAMPTZ '2026-12-19 09:30:00+00', 'ACTIVE'),
(52, 15, TIMESTAMPTZ '2026-12-18 20:30:00+00', TIMESTAMPTZ '2026-12-19 09:30:00+00', 'ACTIVE'),
(53, 19, TIMESTAMPTZ '2026-12-18 20:30:00+00', TIMESTAMPTZ '2026-12-19 09:30:00+00', 'ACTIVE'),
-- Leg 15 (2026-12-19 11:00-14:30)
(54, 5,  TIMESTAMPTZ '2026-12-19 09:30:00+00', TIMESTAMPTZ '2026-12-19 15:30:00+00', 'ACTIVE'),
(55, 7,  TIMESTAMPTZ '2026-12-19 09:30:00+00', TIMESTAMPTZ '2026-12-19 14:30:00+00', 'ACTIVE'),
(56, 12, TIMESTAMPTZ '2026-12-19 09:30:00+00', TIMESTAMPTZ '2026-12-19 14:30:00+00', 'ACTIVE'),
(57, 16, TIMESTAMPTZ '2026-12-19 09:30:00+00', TIMESTAMPTZ '2026-12-19 14:30:00+00', 'ACTIVE'),
-- Leg 16 (2026-12-20 08:00-12:30) — DRAFT; crew 14 (DXB base) works CAI->FRA
(58, 14, TIMESTAMPTZ '2026-12-20 06:30:00+00', TIMESTAMPTZ '2026-12-20 13:30:00+00', 'ACTIVE'),
-- Leg 17 (2026-12-22 08:00-13:30) — Capt. Hany medical expired 2026-12-18
(59, 2,  TIMESTAMPTZ '2026-12-22 06:30:00+00', TIMESTAMPTZ '2026-12-22 14:30:00+00', 'ACTIVE'),
(60, 8,  TIMESTAMPTZ '2026-12-22 06:30:00+00', TIMESTAMPTZ '2026-12-22 14:30:00+00', 'ACTIVE'),
(61, 12, TIMESTAMPTZ '2026-12-22 06:30:00+00', TIMESTAMPTZ '2026-12-22 14:30:00+00', 'ACTIVE'),
(62, 16, TIMESTAMPTZ '2026-12-22 06:30:00+00', TIMESTAMPTZ '2026-12-22 14:30:00+00', 'ACTIVE'),
(63, 19, TIMESTAMPTZ '2026-12-22 06:30:00+00', TIMESTAMPTZ '2026-12-22 14:30:00+00', 'ACTIVE'),
-- Leg 18 (2026-12-25 10:00-13:30) — FO. Omar rating expired 2026-12-20
(64, 4,  TIMESTAMPTZ '2026-12-25 08:30:00+00', TIMESTAMPTZ '2026-12-25 14:30:00+00', 'ACTIVE'),
(65, 6,  TIMESTAMPTZ '2026-12-25 08:30:00+00', TIMESTAMPTZ '2026-12-25 14:30:00+00', 'ACTIVE'),
(66, 11, TIMESTAMPTZ '2026-12-25 08:30:00+00', TIMESTAMPTZ '2026-12-25 14:30:00+00', 'ACTIVE'),
(67, 16, TIMESTAMPTZ '2026-12-25 08:30:00+00', TIMESTAMPTZ '2026-12-25 14:30:00+00', 'ACTIVE'),
-- Leg 19 (2026-12-29 09:00-14:00) — FA. Khaled SEP-GEN expired 2026-12-28
(68, 1,  TIMESTAMPTZ '2026-12-29 07:30:00+00', TIMESTAMPTZ '2026-12-29 15:00:00+00', 'ACTIVE'),
(69, 7,  TIMESTAMPTZ '2026-12-29 07:30:00+00', TIMESTAMPTZ '2026-12-29 15:00:00+00', 'ACTIVE'),
(70, 13, TIMESTAMPTZ '2026-12-29 07:30:00+00', TIMESTAMPTZ '2026-12-29 15:00:00+00', 'ACTIVE'),
(71, 17, TIMESTAMPTZ '2026-12-29 07:30:00+00', TIMESTAMPTZ '2026-12-29 15:00:00+00', 'ACTIVE'),
-- Monthly cumulative duty-hour violation support: crew 19 (5 extra long duties)
(73, 19, TIMESTAMPTZ '2026-12-23 06:00:00+00', TIMESTAMPTZ '2026-12-23 19:00:00+00', 'ACTIVE'),
(74, 19, TIMESTAMPTZ '2026-12-24 07:30:00+00', TIMESTAMPTZ '2026-12-24 20:30:00+00', 'ACTIVE'),
(75, 19, TIMESTAMPTZ '2026-12-25 09:00:00+00', TIMESTAMPTZ '2026-12-25 22:00:00+00', 'ACTIVE'),
(76, 19, TIMESTAMPTZ '2026-12-26 10:30:00+00', TIMESTAMPTZ '2026-12-26 23:30:00+00', 'ACTIVE'),
(77, 19, TIMESTAMPTZ '2026-12-27 12:00:00+00', TIMESTAMPTZ '2026-12-28 01:00:00+00', 'ACTIVE'),
-- Monthly cumulative duty-hour violation support: crew 18 (7 extra long duties)
(78, 18, TIMESTAMPTZ '2026-12-21 06:00:00+00', TIMESTAMPTZ '2026-12-21 19:00:00+00', 'ACTIVE'),
(79, 18, TIMESTAMPTZ '2026-12-22 07:30:00+00', TIMESTAMPTZ '2026-12-22 20:30:00+00', 'ACTIVE'),
(80, 18, TIMESTAMPTZ '2026-12-23 09:00:00+00', TIMESTAMPTZ '2026-12-23 22:00:00+00', 'ACTIVE'),
(81, 18, TIMESTAMPTZ '2026-12-24 10:30:00+00', TIMESTAMPTZ '2026-12-24 23:30:00+00', 'ACTIVE'),
(82, 18, TIMESTAMPTZ '2026-12-25 12:00:00+00', TIMESTAMPTZ '2026-12-26 01:00:00+00', 'ACTIVE'),
(83, 18, TIMESTAMPTZ '2026-12-26 13:30:00+00', TIMESTAMPTZ '2026-12-27 02:30:00+00', 'ACTIVE'),
(84, 18, TIMESTAMPTZ '2026-12-27 15:00:00+00', TIMESTAMPTZ '2026-12-28 04:00:00+00', 'ACTIVE');

-- ============================================================================
-- TIER 5 — DEPENDS ON TIER 4
-- ============================================================================

-- 15. LEG ASSIGNMENTS (78 versioned placements)
-- Leg 1 CPT shows chained swap lineage: assignment 1 (v1, SUPERSEDED)
--   -> assignment 2 (v2, SUPERSEDED) -> assignment 3 (v3, ACTIVE).
-- Assignment 27 (crew 15, Leg 6 FA) starts ACTIVE and is auto-flagged by the
--   absence trigger when ABS-2026-001 is inserted above.
INSERT INTO leg_assignments (leg_assignment_id, duty_period_id, required_position_id, assignment_version, status) VALUES
-- Leg 1
(1,  1,  1,  1, 'SUPERSEDED'),
(2,  6,  1,  2, 'SUPERSEDED'),
(3,  72, 1,  3, 'ACTIVE'),
(4,  2,  2,  1, 'ACTIVE'),
(5,  3,  3,  1, 'ACTIVE'),
(6,  4,  4,  1, 'ACTIVE'),
(7,  5,  4,  1, 'ACTIVE'),
-- Leg 2
(8,  7,  5,  1, 'ACTIVE'),
(9,  8,  6,  1, 'ACTIVE'),
(10, 9,  7,  1, 'ACTIVE'),
(11, 10, 8,  1, 'ACTIVE'),
(12, 11, 8,  1, 'ACTIVE'),
-- Leg 3 (LHR->JFK): FO and one FA unfilled
(13, 15, 9,  1, 'ACTIVE'),
(14, 13, 11, 1, 'ACTIVE'),
(15, 14, 12, 1, 'ACTIVE'),
-- Leg 4 (one FA unfilled)
(16, 16, 13, 1, 'ACTIVE'),
(17, 17, 14, 1, 'ACTIVE'),
(18, 18, 15, 1, 'ACTIVE'),
(19, 19, 16, 1, 'ACTIVE'),
-- Leg 5
(20, 16, 17, 1, 'ACTIVE'),
(21, 17, 18, 1, 'ACTIVE'),
(22, 18, 19, 1, 'ACTIVE'),
(23, 19, 20, 1, 'ACTIVE'),
-- Leg 6 (assignment 27 will be FLAGGED after sick absence)
(24, 20, 21, 1, 'ACTIVE'),
(25, 21, 22, 1, 'ACTIVE'),
(26, 22, 23, 1, 'ACTIVE'),
(27, 23, 24, 1, 'ACTIVE'),
(28, 24, 24, 1, 'ACTIVE'),
-- Leg 7
(29, 20, 25, 1, 'ACTIVE'),
(30, 21, 26, 1, 'ACTIVE'),
(31, 22, 27, 1, 'ACTIVE'),
(32, 25, 28, 1, 'ACTIVE'),
-- Leg 8
(33, 26, 29, 1, 'ACTIVE'),
(34, 27, 30, 1, 'ACTIVE'),
(35, 28, 31, 1, 'ACTIVE'),
(36, 29, 32, 1, 'ACTIVE'),
-- Leg 9 (FO and one FA unfilled)
(37, 30, 33, 1, 'ACTIVE'),
(38, 31, 35, 1, 'ACTIVE'),
(39, 32, 36, 1, 'ACTIVE'),
-- Leg 10
(40, 33, 37, 1, 'ACTIVE'),
(41, 34, 38, 1, 'ACTIVE'),
(42, 35, 39, 1, 'ACTIVE'),
(43, 36, 40, 1, 'ACTIVE'),
-- Leg 11
(44, 37, 41, 1, 'ACTIVE'),
(45, 38, 42, 1, 'ACTIVE'),
(46, 39, 43, 1, 'ACTIVE'),
(47, 40, 44, 1, 'ACTIVE'),
(48, 41, 44, 1, 'ACTIVE'),
-- Leg 12
(49, 42, 45, 1, 'ACTIVE'),
(50, 43, 46, 1, 'ACTIVE'),
(51, 44, 47, 1, 'ACTIVE'),
(52, 45, 48, 1, 'ACTIVE'),
-- Leg 13 (both FAs unfilled)
(53, 46, 49, 1, 'ACTIVE'),
(54, 47, 50, 1, 'ACTIVE'),
(55, 48, 51, 1, 'ACTIVE'),
-- Leg 14
(56, 49, 53, 1, 'ACTIVE'),
(57, 50, 54, 1, 'ACTIVE'),
(58, 51, 55, 1, 'ACTIVE'),
(59, 52, 56, 1, 'ACTIVE'),
(60, 53, 56, 1, 'ACTIVE'),
-- Leg 15
(61, 54, 57, 1, 'ACTIVE'),
(62, 55, 58, 1, 'ACTIVE'),
(63, 56, 59, 1, 'ACTIVE'),
(64, 57, 60, 1, 'ACTIVE'),
-- Leg 16 (DRAFT; home-base mismatch: crew 14 based at DXB works CAI->FRA)
(65, 58, 63, 1, 'ACTIVE'),
-- Leg 17 (crew 2 medical expired before departure)
(66, 59, 65, 1, 'ACTIVE'),
(67, 60, 66, 1, 'ACTIVE'),
(68, 61, 67, 1, 'ACTIVE'),
(69, 62, 68, 1, 'ACTIVE'),
(70, 63, 68, 1, 'ACTIVE'),
-- Leg 18 (crew 6 type rating expired before departure)
(71, 64, 69, 1, 'ACTIVE'),
(72, 65, 70, 1, 'ACTIVE'),
(73, 66, 71, 1, 'ACTIVE'),
(74, 67, 72, 1, 'ACTIVE'),
-- Leg 19 (crew 17 SEP-GEN expired before departure; one FA unfilled)
(75, 68, 73, 1, 'ACTIVE'),
(76, 69, 74, 1, 'ACTIVE'),
(77, 70, 75, 1, 'ACTIVE'),
(78, 71, 76, 1, 'ACTIVE');

-- 14. ABSENCES (15 records; inserted AFTER assignments so R08 trigger flags crew 15)
INSERT INTO absences (crew_member_id, absence_type, start_ts, end_ts, report_ref) VALUES
(15, 'SICK',     TIMESTAMPTZ '2026-12-14 00:00:00+00', TIMESTAMPTZ '2026-12-15 23:59:00+00', 'ABS-2026-001'),
(20, 'VACATION', TIMESTAMPTZ '2026-12-01 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-002'),
(10, 'SICK',     TIMESTAMPTZ '2026-12-10 06:00:00+00', TIMESTAMPTZ '2026-12-11 22:00:00+00', 'ABS-2026-003'),
(13, 'SICK',     TIMESTAMPTZ '2026-12-18 00:00:00+00', TIMESTAMPTZ '2026-12-19 23:59:00+00', 'ABS-2026-004'),
(11, 'VACATION', TIMESTAMPTZ '2026-12-26 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-005'),
(16, 'SICK',     TIMESTAMPTZ '2026-12-26 00:00:00+00', TIMESTAMPTZ '2026-12-27 23:59:00+00', 'ABS-2026-006'),
(5,  'VACATION', TIMESTAMPTZ '2026-12-26 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-007'),
(9,  'SICK',     TIMESTAMPTZ '2026-12-23 00:00:00+00', TIMESTAMPTZ '2026-12-24 23:59:00+00', 'ABS-2026-008'),
(18, 'TRAINING', TIMESTAMPTZ '2026-12-29 00:00:00+00', TIMESTAMPTZ '2026-12-30 23:59:00+00', 'ABS-2026-009'),
(19, 'VACATION', TIMESTAMPTZ '2026-12-29 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-010'),
(14, 'SICK',     TIMESTAMPTZ '2026-12-29 00:00:00+00', TIMESTAMPTZ '2026-12-30 23:59:00+00', 'ABS-2026-011'),
(3,  'VACATION', TIMESTAMPTZ '2026-12-28 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-012'),
(7,  'OTHER',    TIMESTAMPTZ '2026-12-26 00:00:00+00', TIMESTAMPTZ '2026-12-27 23:59:00+00', 'ABS-2026-013'),
(8,  'VACATION', TIMESTAMPTZ '2026-12-29 00:00:00+00', TIMESTAMPTZ '2026-12-31 23:59:00+00', 'ABS-2026-014'),
(12, 'TRAINING', TIMESTAMPTZ '2026-12-23 00:00:00+00', TIMESTAMPTZ '2026-12-24 23:59:00+00', 'ABS-2026-015');


-- 16. ROSTER SWAPS (6 swap requests; swaps 1 and 2 form a chained approval)
INSERT INTO roster_swaps (roster_swap_id, swap_ref, requested_ts, status) VALUES
(1, 'SW-2026-001', TIMESTAMPTZ '2026-12-11 16:00:00+00', 'APPROVED'),
(2, 'SW-2026-002', TIMESTAMPTZ '2026-12-11 18:30:00+00', 'APPROVED'),
(3, 'SW-2026-003', TIMESTAMPTZ '2026-12-12 09:00:00+00', 'PENDING'),
(4, 'SW-2026-004', TIMESTAMPTZ '2026-12-12 10:15:00+00', 'REJECTED'),
(5, 'SW-2026-005', TIMESTAMPTZ '2026-12-12 11:30:00+00', 'PENDING'),
(6, 'SW-2026-006', TIMESTAMPTZ '2026-12-12 12:45:00+00', 'REJECTED');

-- 17. SWAP ITEMS (6 items linking outgoing and replacement assignment versions)
INSERT INTO swap_items (roster_swap_id, outgoing_assignment_id, replacement_assignment_id) VALUES
(1, 1,  2),     -- approved: Capt. Tarek out, Capt. Nadia in (Leg 1 CPT v1 -> v2)
(2, 2,  3),     -- approved: Capt. Nadia out, Capt. Karim in (Leg 1 CPT v2 -> v3)
(3, 47, NULL),  -- pending: FA. Yasmin requests swap on Leg 11 FA
(4, 9,  NULL),  -- rejected: FO. Youssef swap request on Leg 2 FO
(5, 46, NULL),  -- pending: Purser Dina requests swap on Leg 11 PUR
(6, 57, NULL);  -- rejected: FO. Layla swap request on Leg 14 FO

-- ============================================================================
-- SEQUENCE SYNCHRONISATION (explicit IDs above -> advance identity sequences)
-- ============================================================================
SELECT setval(pg_get_serial_sequence('ranks', 'rank_id'), (SELECT MAX(rank_id) FROM ranks));
SELECT setval(pg_get_serial_sequence('airports', 'airport_id'), (SELECT MAX(airport_id) FROM airports));
SELECT setval(pg_get_serial_sequence('crew_positions', 'crew_position_id'), (SELECT MAX(crew_position_id) FROM crew_positions));
SELECT setval(pg_get_serial_sequence('aircraft_types', 'aircraft_type_id'), (SELECT MAX(aircraft_type_id) FROM aircraft_types));
SELECT setval(pg_get_serial_sequence('qualification_types', 'qualification_type_id'), (SELECT MAX(qualification_type_id) FROM qualification_types));
SELECT setval(pg_get_serial_sequence('flights', 'flight_id'), (SELECT MAX(flight_id) FROM flights));
SELECT setval(pg_get_serial_sequence('bases', 'base_id'), (SELECT MAX(base_id) FROM bases));
SELECT setval(pg_get_serial_sequence('crew_members', 'crew_member_id'), (SELECT MAX(crew_member_id) FROM crew_members));
SELECT setval(pg_get_serial_sequence('flight_legs', 'flight_leg_id'), (SELECT MAX(flight_leg_id) FROM flight_legs));
SELECT setval(pg_get_serial_sequence('required_positions', 'required_position_id'), (SELECT MAX(required_position_id) FROM required_positions));
SELECT setval(pg_get_serial_sequence('crew_qualifications', 'crew_qualification_id'), (SELECT MAX(crew_qualification_id) FROM crew_qualifications));
SELECT setval(pg_get_serial_sequence('duty_periods', 'duty_period_id'), (SELECT MAX(duty_period_id) FROM duty_periods));
SELECT setval(pg_get_serial_sequence('leg_assignments', 'leg_assignment_id'), (SELECT MAX(leg_assignment_id) FROM leg_assignments));
SELECT setval(pg_get_serial_sequence('absences', 'absence_id'), (SELECT MAX(absence_id) FROM absences));
SELECT setval(pg_get_serial_sequence('roster_swaps', 'roster_swap_id'), (SELECT MAX(roster_swap_id) FROM roster_swaps));
SELECT setval(pg_get_serial_sequence('swap_items', 'swap_item_id'), (SELECT MAX(swap_item_id) FROM swap_items));

COMMIT;

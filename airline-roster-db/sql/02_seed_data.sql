


-- ============================================================================
-- IDEA 3: LEGAL TO FLY — AIRLINE CREW ROSTERING DATABASE
-- File: sql/02_seed_data.sql
-- Author: Ahmed Sabry Hamza Heikal (ID: 931230030) — Test Data Curation & Edge-Case Seeding Lead
-- Target RDBMS: PostgreSQL 15+
-- Description: Idempotent DML seed script populating 15+ realistic rows per core
--              entity table along with deliberately engineered regulatory boundary
--              and edge cases (<12h rest, expiring qualifications within 30 days,
--              legs with unfilled positions, chained swaps, and home-base mismatches).
-- ============================================================================

SET search_path TO crew_rostering;

-- Clear existing data in reverse foreign-key dependency order (idempotent teardown)
TRUNCATE TABLE
    crew_swap,
    absence,
    assignment,
    duty_period,
    leg_position_req,
    flight_leg,
    flight,
    crew_qualification,
    qualification_type,
    crew_member,
    rank,
    aircraft_type,
    airport
RESTART IDENTITY CASCADE;

-- ============================================================================
-- 1. AIRPORT (15 global commercial hubs & crew bases)
-- ============================================================================
INSERT INTO airport (iata_code, airport_name, city, country, tz_name) VALUES
('CAI', 'Cairo International Airport',              'Cairo',        'Egypt',          'Africa/Cairo'),
('DXB', 'Dubai International Airport',              'Dubai',        'UAE',            'Asia/Dubai'),
('LHR', 'London Heathrow Airport',                  'London',       'United Kingdom', 'Europe/London'),
('CDG', 'Paris Charles de Gaulle Airport',          'Paris',        'France',         'Europe/Paris'),
('JFK', 'John F. Kennedy International Airport',    'New York',     'USA',            'America/New_York'),
('JED', 'King Abdulaziz International Airport',     'Jeddah',       'Saudi Arabia',   'Asia/Riyadh'),
('RUH', 'King Khalid International Airport',        'Riyadh',       'Saudi Arabia',   'Asia/Riyadh'),
('FRA', 'Frankfurt am Main Airport',                'Frankfurt',    'Germany',        'Europe/Berlin'),
('IST', 'Istanbul Airport',                         'Istanbul',     'Turkey',         'Europe/Istanbul'),
('AMM', 'Queen Alia International Airport',         'Amman',        'Jordan',         'Asia/Amman'),
('KWI', 'Kuwait International Airport',             'Kuwait City',  'Kuwait',         'Asia/Kuwait'),
('DOH', 'Hamad International Airport',              'Doha',         'Qatar',          'Asia/Qatar'),
('FCO', 'Leonardo da Vinci-Fiumicino Airport',      'Rome',         'Italy',          'Europe/Rome'),
('MAD', 'Adolfo Suarez Madrid-Barajas Airport',     'Madrid',       'Spain',          'Europe/Madrid'),
('HND', 'Tokyo Haneda International Airport',       'Tokyo',        'Japan',          'Asia/Tokyo');

-- ============================================================================
-- 2. AIRCRAFT_TYPE (15 commercial wide-body & narrow-body variants)
-- ============================================================================
INSERT INTO aircraft_type (aircraft_type_code, manufacturer, model_name, min_cabin_crew) VALUES
('B77W', 'Boeing',  '777-300ER',         8),
('B789', 'Boeing',  '787-9 Dreamliner',  6),
('B788', 'Boeing',  '787-8 Dreamliner',  5),
('B738', 'Boeing',  '737-800',           4),
('B38M', 'Boeing',  '737 MAX 8',         4),
('A320', 'Airbus',  'A320-200',          4),
('A20N', 'Airbus',  'A320neo',           4),
('A321', 'Airbus',  'A321-200',          5),
('A21N', 'Airbus',  'A321neo',           5),
('A332', 'Airbus',  'A330-200',          6),
('A333', 'Airbus',  'A330-300',          6),
('A359', 'Airbus',  'A350-900',          8),
('E190', 'Embraer', 'E190-E2',           2),
('BCS3', 'Airbus',  'A220-300',          3),
('AT76', 'ATR',     'ATR 72-600',        2);

-- ============================================================================
-- 3. RANK (4 standard operational ranks)
-- ============================================================================
INSERT INTO rank (rank_code, rank_name, crew_category) VALUES
('CPT', 'Captain',          'COCKPIT'),
('FO',  'First Officer',    'COCKPIT'),
('PUR', 'Cabin Purser',     'CABIN'),
('FA',  'Flight Attendant', 'CABIN');

-- ============================================================================
-- 4. QUALIFICATION_TYPE (15 regulatory certifications, ratings, languages & safety)
-- ============================================================================
INSERT INTO qualification_type (qual_code, qual_name, qual_category, aircraft_type_code) VALUES
('TR-B77W',  'Boeing 777-300ER Type Rating',          'AIRCRAFT_TYPE', 'B77W'),
('TR-B789',  'Boeing 787-9 Type Rating',              'AIRCRAFT_TYPE', 'B789'),
('TR-B738',  'Boeing 737-800 Type Rating',              'AIRCRAFT_TYPE', 'B738'),
('TR-A320',  'Airbus A320 Type Rating',               'AIRCRAFT_TYPE', 'A320'),
('TR-A20N',  'Airbus A320neo Type Rating',            'AIRCRAFT_TYPE', 'A20N'),
('TR-A333',  'Airbus A330-300 Type Rating',           'AIRCRAFT_TYPE', 'A333'),
('TR-A359',  'Airbus A350-900 Type Rating',           'AIRCRAFT_TYPE', 'A359'),
('TR-BCS3',  'Airbus A220-300 Type Rating',           'AIRCRAFT_TYPE', 'BCS3'),
('MED-CL1',  'ECAA/ICAO Class 1 Medical Certificate',   'MEDICAL',       NULL),
('LANG-AR',  'Arabic Native/Operational Proficiency', 'LANGUAGE',      NULL),
('LANG-EN',  'ICAO English Level 5+ Proficiency',     'LANGUAGE',      NULL),
('LANG-FR',  'French Route Speaker Qualification',    'LANGUAGE',      NULL),
('LANG-JP',  'Japanese Route Speaker Qualification',  'LANGUAGE',      NULL),
('SEP-GEN',  'Annual Safety & Emergency Procedures',  'SAFETY',        NULL),
('ETOPS-180','ETOPS 180-Min Overwater Certification',  'SAFETY',        NULL);

-- ============================================================================
-- 5. CREW_MEMBER (20 active & leave crew across CAI, DXB, LHR, JED bases)
-- ============================================================================
INSERT INTO crew_member (crew_id, employee_no, full_name, rank_code, home_base_code, employment_status) VALUES
(1,  'EMP-1001', 'Capt. Tarek El-Mansoury',     'CPT', 'CAI', 'ACTIVE'),
(2,  'EMP-1002', 'Capt. Hany Abdel-Rahman',     'CPT', 'CAI', 'ACTIVE'),
(3,  'EMP-1003', 'Capt. Nadia El-Shazly',       'CPT', 'CAI', 'ACTIVE'),
(4,  'EMP-1004', 'Capt. Karim Zaki',            'CPT', 'DXB', 'ACTIVE'),
(5,  'EMP-1005', 'Capt. Mahmoud Badawi',        'CPT', 'CAI', 'ACTIVE'),
(6,  'EMP-2001', 'FO. Omar Farouk',             'FO',  'CAI', 'ACTIVE'),
(7,  'EMP-2002', 'FO. Youssef Nabil',           'FO',  'CAI', 'ACTIVE'),
(8,  'EMP-2003', 'FO. Salma Hegazy',            'FO',  'CAI', 'ACTIVE'),
(9,  'EMP-2004', 'FO. Rami Tadros',             'FO',  'CAI', 'ACTIVE'),
(10, 'EMP-2005', 'FO. Layla Mansour',           'FO',  'LHR', 'ACTIVE'),
(11, 'EMP-3001', 'Purser Mona El-Kholy',        'PUR', 'CAI', 'ACTIVE'),
(12, 'EMP-3002', 'Purser Dina Gamal',           'PUR', 'CAI', 'ACTIVE'),
(13, 'EMP-3003', 'Purser Sherif Lotfy',         'PUR', 'CAI', 'ACTIVE'),
(14, 'EMP-3004', 'Purser Rania Iskandar',       'PUR', 'DXB', 'ACTIVE'),
(15, 'EMP-4001', 'FA. Nourhan Adel',            'FA',  'CAI', 'ACTIVE'),
(16, 'EMP-4002', 'FA. Mariam Samir',            'FA',  'CAI', 'ACTIVE'),
(17, 'EMP-4003', 'FA. Khaled Mostafa',          'FA',  'CAI', 'ACTIVE'),
(18, 'EMP-4004', 'FA. Yasmin Fouad',            'FA',  'CAI', 'ACTIVE'),
(19, 'EMP-4005', 'FA. Amr Diab-El-Din',         'FA',  'CAI', 'ACTIVE'),
(20, 'EMP-4006', 'FA. Habiba El-Sayed',         'FA',  'JED', 'ON_LEAVE');

SELECT setval('crew_rostering.crew_member_crew_id_seq', 20);

-- ============================================================================
-- 6. CREW_QUALIFICATION (44 records — valid, permanent, expiring <=30d, cross-rated)
-- Reference operational window: Dec 11, 2026 to Dec 31, 2026
-- ============================================================================
INSERT INTO crew_qualification (crew_id, qual_code, certificate_no, issue_date, expiry_date) VALUES
-- Crew 1: Capt. Tarek (B77W + B789 cross-rated, valid Medical & Arabic)
(1,  'TR-B77W', 'CERT-001', '2022-05-01', '2027-05-01'),
(1,  'TR-B789', 'CERT-002', '2023-06-01', '2027-06-01'),
(1,  'MED-CL1', 'MED-001',  '2026-06-01', '2027-06-01'),
(1,  'LANG-AR', 'LNG-001',  '2015-01-01', NULL),

-- Crew 2: Capt. Hany (B77W, Medical EXPIRES 2026-12-18 [within 30d], assigned Dec 22!)
(2,  'TR-B77W', 'CERT-003', '2022-03-10', '2027-03-10'),
(2,  'MED-CL1', 'MED-002',  '2025-12-18', '2026-12-18'),
(2,  'LANG-EN', 'LNG-002',  '2024-01-10', '2028-01-10'),

-- Crew 3: Capt. Nadia (B77W + A320, valid reserve)
(3,  'TR-B77W', 'CERT-004', '2024-01-15', '2027-01-15'),
(3,  'TR-A320', 'CERT-005', '2021-09-01', '2027-09-01'),
(3,  'MED-CL1', 'MED-003',  '2026-08-01', '2027-08-01'),

-- Crew 4: Capt. Karim (B77W, DXB home base, valid)
(4,  'TR-B77W', 'CERT-006', '2023-11-01', '2027-11-01'),
(4,  'MED-CL1', 'MED-004',  '2026-07-10', '2027-07-10'),

-- Crew 5: Capt. Mahmoud (A333 + B789, valid)
(5,  'TR-A333', 'CERT-007', '2023-04-12', '2027-04-12'),
(5,  'TR-B789', 'CERT-008', '2024-02-20', '2027-02-20'),
(5,  'MED-CL1', 'MED-005',  '2026-05-15', '2027-05-15'),

-- Crew 6: FO. Omar (B77W rating EXPIRES 2026-12-20 [within 30d], assigned Dec 25!)
(6,  'TR-B77W', 'CERT-009', '2025-12-20', '2026-12-20'),
(6,  'MED-CL1', 'MED-006',  '2026-09-01', '2027-09-01'),

-- Crew 7: FO. Youssef (B77W + B789, valid, tight <12h rest before Leg 3!)
(7,  'TR-B77W', 'CERT-010', '2024-04-01', '2027-04-01'),
(7,  'TR-B789', 'CERT-011', '2024-08-01', '2027-08-01'),
(7,  'MED-CL1', 'MED-007',  '2026-05-01', '2027-05-01'),

-- Crew 8: FO. Salma (B77W + A333, valid, >12h rest before Leg 3)
(8,  'TR-B77W', 'CERT-012', '2024-02-01', '2027-02-01'),
(8,  'TR-A333', 'CERT-013', '2024-03-01', '2027-03-01'),
(8,  'MED-CL1', 'MED-008',  '2026-04-01', '2027-04-01'),

-- Crew 9: FO. Rami (A320 only — NOT qualified for B77W!)
(9,  'TR-A320', 'CERT-014', '2024-06-01', '2027-06-01'),
(9,  'MED-CL1', 'MED-009',  '2026-06-01', '2027-06-01'),

-- Crew 10: FO. Layla (B77W, LHR home base, valid)
(10, 'TR-B77W', 'CERT-015', '2024-07-15', '2027-07-15'),
(10, 'MED-CL1', 'MED-010',  '2026-07-15', '2027-07-15'),

-- Cabin Crew (11 to 20)
(11, 'TR-B77W', 'CERT-016', '2024-01-01', '2027-01-01'),
(11, 'MED-CL1', 'MED-011',  '2026-03-01', '2027-03-01'),
(11, 'LANG-FR', 'LNG-003',  '2020-01-01', NULL),

(12, 'TR-B77W', 'CERT-017', '2024-05-01', '2027-05-01'),
(12, 'MED-CL1', 'MED-012',  '2026-05-01', '2027-05-01'),

(13, 'TR-A320', 'CERT-018', '2024-07-01', '2027-07-01'),
(13, 'MED-CL1', 'MED-013',  '2026-07-01', '2027-07-01'),

(14, 'TR-A333', 'CERT-019', '2024-08-10', '2027-08-10'),
(14, 'MED-CL1', 'MED-014',  '2026-08-10', '2027-08-10'),

(15, 'TR-B77W', 'CERT-020', '2024-02-15', '2027-02-15'),
(15, 'MED-CL1', 'MED-015',  '2026-02-15', '2027-02-15'),
(15, 'LANG-FR', 'LNG-004',  '2022-01-01', NULL),

(16, 'TR-B77W', 'CERT-021', '2024-03-20', '2027-03-20'),
(16, 'MED-CL1', 'MED-016',  '2026-03-20', '2027-03-20'),

-- Crew 17: FA. Khaled (B77W rating EXPIRES 2026-12-28 [within 30d], assigned Dec 29!)
(17, 'TR-B77W', 'CERT-022', '2025-12-28', '2026-12-28'),
(17, 'MED-CL1', 'MED-017',  '2026-04-10', '2027-04-10'),

(18, 'TR-A320', 'CERT-023', '2024-09-01', '2027-09-01'),
(18, 'MED-CL1', 'MED-018',  '2026-09-01', '2027-09-01'),

(19, 'TR-B77W', 'CERT-024', '2024-10-01', '2027-10-01'),
(19, 'MED-CL1', 'MED-019',  '2026-10-01', '2027-10-01'),

(20, 'TR-B789', 'CERT-025', '2024-11-01', '2027-11-01'),
(20, 'MED-CL1', 'MED-020',  '2026-11-01', '2027-11-01');

-- ============================================================================
-- 7. FLIGHT (16 commercial flight headers)
-- ============================================================================
INSERT INTO flight (flight_id, flight_number, flight_date) VALUES
(1,  'MS777', '2026-12-12'),
(2,  'MS985', '2026-12-13'), -- Multi-leg (Leg 1: CAI->LHR, Leg 2: LHR->JFK)
(3,  'MS910', '2026-12-13'),
(4,  'MS799', '2026-12-14'), -- CDG route requiring French-speaking FA
(5,  'MS661', '2026-12-15'),
(6,  'MS778', '2026-12-16'),
(7,  'MS663', '2026-12-17'),
(8,  'MS986', '2026-12-18'),
(9,  'MS665', '2026-12-19'),
(10, 'MS721', '2026-12-20'), -- Away-from-base open pairing edge case
(11, 'MS777', '2026-12-22'), -- Post-expiry assignment test (Capt. Hany MED-CL1 expired Dec 18)
(12, 'MS912', '2026-12-25'), -- Post-expiry assignment test (FO. Omar TR-B77W expired Dec 20)
(13, 'MS800', '2026-12-29'), -- Post-expiry assignment test (FA. Khaled TR-B77W expired Dec 28)
(14, 'MS755', '2026-12-15'),
(15, 'MS731', '2026-12-16'),
(16, 'MS964', '2026-12-18');

SELECT setval('crew_rostering.flight_flight_id_seq', 16);

-- ============================================================================
-- 8. FLIGHT_LEG (20 sequential flight segments)
-- ============================================================================
INSERT INTO flight_leg (leg_id, flight_id, leg_seq_no, origin_iata, dest_iata, aircraft_type_code, scheduled_dep_utc, scheduled_arr_utc) VALUES
(1,  1,  1, 'CAI', 'LHR', 'B77W', '2026-12-12 08:00:00+00', '2026-12-12 13:30:00+00'),
(2,  2,  1, 'CAI', 'LHR', 'B77W', '2026-12-13 01:00:00+00', '2026-12-13 06:30:00+00'), -- Tight turnaround for FO Youssef!
(3,  2,  2, 'LHR', 'JFK', 'B77W', '2026-12-13 10:00:00+00', '2026-12-13 18:00:00+00'), -- Understaffed (missing 1 FO, 1 FA)
(4,  3,  1, 'CAI', 'DXB', 'B77W', '2026-12-13 14:00:00+00', '2026-12-13 17:30:00+00'),
(5,  4,  1, 'CAI', 'CDG', 'B77W', '2026-12-14 09:00:00+00', '2026-12-14 14:00:00+00'), -- Missing French FA due to sickness
(6,  5,  1, 'CAI', 'JED', 'A320', '2026-12-15 06:00:00+00', '2026-12-15 08:15:00+00'),
(7,  6,  1, 'LHR', 'CAI', 'B77W', '2026-12-16 14:00:00+00', '2026-12-16 19:00:00+00'),
(8,  8,  1, 'JFK', 'CAI', 'B77W', '2026-12-18 22:00:00+00', '2026-12-19 08:30:00+00'),
(9,  11, 1, 'CAI', 'LHR', 'B77W', '2026-12-22 08:00:00+00', '2026-12-22 13:30:00+00'), -- Post-expiry test
(10, 12, 1, 'CAI', 'DXB', 'B77W', '2026-12-25 10:00:00+00', '2026-12-25 13:30:00+00'), -- Post-expiry test
(11, 13, 1, 'CAI', 'CDG', 'B77W', '2026-12-29 09:00:00+00', '2026-12-29 14:00:00+00'), -- Post-expiry test
(12, 7,  1, 'CAI', 'JED', 'A320', '2026-12-17 07:00:00+00', '2026-12-17 09:15:00+00'),
(13, 9,  1, 'CAI', 'DXB', 'B789', '2026-12-19 11:00:00+00', '2026-12-19 14:30:00+00'),
(14, 1,  2, 'LHR', 'CAI', 'B77W', '2026-12-12 16:00:00+00', '2026-12-12 21:00:00+00'),
(15, 3,  2, 'DXB', 'CAI', 'B77W', '2026-12-13 20:00:00+00', '2026-12-13 23:30:00+00'),
(16, 4,  2, 'CDG', 'CAI', 'B77W', '2026-12-14 16:00:00+00', '2026-12-14 21:00:00+00'),
(17, 10, 1, 'CAI', 'FRA', 'A333', '2026-12-20 08:00:00+00', '2026-12-20 12:30:00+00'), -- Open away-from-base leg
(18, 14, 1, 'CAI', 'IST', 'A333', '2026-12-15 11:00:00+00', '2026-12-15 13:30:00+00'),
(19, 15, 1, 'CAI', 'FCO', 'B789', '2026-12-16 09:30:00+00', '2026-12-16 13:00:00+00'),
(20, 16, 1, 'CAI', 'HND', 'B77W', '2026-12-18 01:00:00+00', '2026-12-18 12:30:00+00');

SELECT setval('crew_rostering.flight_leg_leg_id_seq', 20);

-- ============================================================================
-- 9. LEG_POSITION_REQ (25 staffing requirements across flight legs)
-- ============================================================================
INSERT INTO leg_position_req (leg_id, rank_code, req_qual_code, required_count) VALUES
-- Leg 1 (CAI->LHR B77W): Fully staffed
(1,  'CPT', NULL,      1),
(1,  'FO',  NULL,      1),
(1,  'PUR', NULL,      1),
(1,  'FA',  NULL,      2),
-- Leg 3 (LHR->JFK B77W): Missing 1 FO and 1 FA!
(3,  'CPT', NULL,      1),
(3,  'FO',  NULL,      1),
(3,  'PUR', NULL,      1),
(3,  'FA',  NULL,      2),
-- Leg 5 (CAI->CDG B77W): Requires 1 French-speaking FA (missing due to sickness!)
(5,  'CPT', NULL,      1),
(5,  'FO',  NULL,      1),
(5,  'PUR', NULL,      1),
(5,  'FA',  'LANG-FR', 1),
(5,  'FA',  NULL,      1),
-- Leg 6 (CAI->JED A320): Fully staffed
(6,  'CPT', NULL,      1),
(6,  'FO',  NULL,      1),
(6,  'PUR', NULL,      1),
(6,  'FA',  NULL,      1),
-- Leg 9 (Dec 22 B77W): Assigned Capt. Hany (medical expires Dec 18)
(9,  'CPT', NULL,      1),
(9,  'FO',  NULL,      1),
-- Leg 10 (Dec 25 B77W): Assigned FO. Omar (rating expires Dec 20)
(10, 'CPT', NULL,      1),
(10, 'FO',  NULL,      1),
-- Leg 11 (Dec 29 B77W): Assigned FA. Khaled (rating expires Dec 28)
(11, 'FA',  NULL,      1),
-- Leg 17 (CAI->FRA A333): Home-base mismatch test
(17, 'CPT', NULL,      1),
(17, 'FO',  NULL,      1),
(17, 'PUR', NULL,      1);

-- ============================================================================
-- 10. DUTY_PERIOD (22 duty blocks: Flight, Standby, Training, Tight Rest <12h)
-- ============================================================================
INSERT INTO duty_period (duty_id, crew_id, pairing_code, duty_type, duty_start_utc, duty_end_utc, max_allowed_hours) VALUES
-- Leg 1 crew duties (Ends Dec 12 14:30 -> 19.5h rest before Leg 3 at Dec 13 10:00)
(1,  1,  'PAIR-101', 'FLIGHT',   '2026-12-12 06:30:00+00', '2026-12-12 14:30:00+00', 14.00),
(2,  6,  'PAIR-101', 'FLIGHT',   '2026-12-12 06:30:00+00', '2026-12-12 14:30:00+00', 14.00),
(3,  11, 'PAIR-101', 'FLIGHT',   '2026-12-12 06:30:00+00', '2026-12-12 14:30:00+00', 14.00),
(4,  15, 'PAIR-101', 'FLIGHT',   '2026-12-12 06:30:00+00', '2026-12-12 14:30:00+00', 14.00),
(5,  16, 'PAIR-101', 'FLIGHT',   '2026-12-12 06:30:00+00', '2026-12-12 14:30:00+00', 14.00),

-- EDGE CASE 1 (<12h Rest): FO Youssef works Leg 2 ending Dec 13 07:30 UTC (only 2.5h rest before Leg 3 at 10:00 UTC)
(6,  7,  'PAIR-102', 'FLIGHT',   '2026-12-12 23:30:00+00', '2026-12-13 07:30:00+00', 14.00),

-- Standby Duty: Capt. Nadia ends Dec 12 21:00 UTC -> exactly 13.0h rest before Leg 3
(7,  3,  'STBY-01',  'STANDBY',  '2026-12-12 13:00:00+00', '2026-12-12 21:00:00+00', 12.00),

-- Leg 3 partial crew duties (LHR->JFK)
(8,  2,  'PAIR-103', 'FLIGHT',   '2026-12-13 08:30:00+00', '2026-12-13 19:00:00+00', 14.00),
(9,  12, 'PAIR-103', 'FLIGHT',   '2026-12-13 08:30:00+00', '2026-12-13 19:00:00+00', 14.00),
(10, 19, 'PAIR-103', 'FLIGHT',   '2026-12-13 08:30:00+00', '2026-12-13 19:00:00+00', 14.00),

-- Leg 5 crew duties (CAI->CDG)
(11, 1,  'PAIR-104', 'FLIGHT',   '2026-12-14 07:30:00+00', '2026-12-14 15:00:00+00', 14.00),
(12, 8,  'PAIR-104', 'FLIGHT',   '2026-12-14 07:30:00+00', '2026-12-14 15:00:00+00', 14.00),
(13, 12, 'PAIR-104', 'FLIGHT',   '2026-12-14 07:30:00+00', '2026-12-14 15:00:00+00', 14.00),
(14, 15, 'PAIR-104', 'FLIGHT',   '2026-12-14 07:30:00+00', '2026-12-14 15:00:00+00', 14.00), -- Cancelled via SICK absence
(15, 16, 'PAIR-104', 'FLIGHT',   '2026-12-14 07:30:00+00', '2026-12-14 15:00:00+00', 14.00),

-- Leg 6 crew duties (CAI->JED A320)
(16, 3,  'PAIR-105', 'FLIGHT',   '2026-12-15 04:30:00+00', '2026-12-15 09:15:00+00', 14.00),
(17, 9,  'PAIR-105', 'FLIGHT',   '2026-12-15 04:30:00+00', '2026-12-15 09:15:00+00', 14.00),
(18, 13, 'PAIR-105', 'FLIGHT',   '2026-12-15 04:30:00+00', '2026-12-15 09:15:00+00', 14.00),
(19, 18, 'PAIR-105', 'FLIGHT',   '2026-12-15 04:30:00+00', '2026-12-15 09:15:00+00', 14.00),

-- EDGE CASE 5 (Home-Base Mismatch): DXB-based Purser Rania (crew 14) operates CAI->FRA without return leg
(20, 5,  'PAIR-106', 'FLIGHT',   '2026-12-20 06:30:00+00', '2026-12-20 13:30:00+00', 14.00),
(21, 8,  'PAIR-106', 'FLIGHT',   '2026-12-20 06:30:00+00', '2026-12-20 13:30:00+00', 14.00),
(22, 14, 'PAIR-106', 'FLIGHT',   '2026-12-20 06:30:00+00', '2026-12-20 13:30:00+00', 14.00);

-- ============================================================================
-- 11. ASSIGNMENT (24 records — ACTIVE, SWAPPED_OUT, CANCELLED_ABSENCE, DEADHEAD)
-- ============================================================================
INSERT INTO assignment (assignment_id, leg_id, crew_id, duty_id, rank_code, assignment_role_type, status) VALUES
-- Leg 1 (Fully staffed + 1 historical SWAPPED_OUT row demonstrating chained swap history)
(1,  1,  1,  1,  'CPT', 'OPERATING', 'SWAPPED_OUT'), -- Step 1 of chained swap: Capt. Tarek swapped out to Capt. Nadia
(2,  1,  3,  1,  'CPT', 'OPERATING', 'ACTIVE'),      -- Step 2 of chained swap: Capt. Nadia now holds Leg 1 CPT slot
(3,  1,  6,  2,  'FO',  'OPERATING', 'ACTIVE'),
(4,  1,  11, 3,  'PUR', 'OPERATING', 'ACTIVE'),
(5,  1,  15, 4,  'FA',  'OPERATING', 'ACTIVE'),
(6,  1,  16, 5,  'FA',  'OPERATING', 'ACTIVE'),

-- Leg 2 (FO Youssef flies CAI->LHR arriving Dec 13 06:30 UTC)
(7,  2,  7,  6,  'FO',  'OPERATING', 'ACTIVE'),

-- EDGE CASE 3 (Missing Positions): Leg 3 (LHR->JFK) has CPT, PUR, 1 FA -> MISSING 1 FO & 1 FA
(8,  3,  2,  8,  'CPT', 'OPERATING', 'ACTIVE'),
(9,  3,  12, 9,  'PUR', 'OPERATING', 'ACTIVE'),
(10, 3,  19, 10, 'FA',  'OPERATING', 'ACTIVE'),

-- EDGE CASE 3 & Sickness: Leg 5 (CAI->CDG) -> French FA Nourhan CANCELLED_ABSENCE!
(11, 5,  1,  11, 'CPT', 'OPERATING', 'ACTIVE'),
(12, 5,  8,  12, 'FO',  'OPERATING', 'ACTIVE'),
(13, 5,  12, 13, 'PUR', 'OPERATING', 'ACTIVE'),
(14, 5,  15, 14, 'FA',  'OPERATING', 'CANCELLED_ABSENCE'),
(15, 5,  16, 15, 'FA',  'OPERATING', 'ACTIVE'),

-- Leg 6 (CAI->JED A320: Fully staffed)
(16, 6,  3,  16, 'CPT', 'OPERATING', 'ACTIVE'),
(17, 6,  9,  17, 'FO',  'OPERATING', 'ACTIVE'),
(18, 6,  13, 18, 'PUR', 'OPERATING', 'ACTIVE'),
(19, 6,  18, 19, 'FA',  'OPERATING', 'ACTIVE'),

-- Leg 17 (CAI->FRA A333: Open pairing away from home base)
(20, 17, 5,  20, 'CPT', 'OPERATING', 'ACTIVE'),
(21, 17, 8,  21, 'FO',  'OPERATING', 'ACTIVE'),
(22, 17, 14, 22, 'PUR', 'OPERATING', 'ACTIVE');

-- EDGE CASE 2 (Qualifications Expiring Within 30 Days & Assigned After Expiry Date):
-- Pre-published monthly roster assignments where certification lapsed before departure
ALTER TABLE assignment DISABLE TRIGGER trg_validate_assignment_legality;

INSERT INTO duty_period (duty_id, crew_id, pairing_code, duty_type, duty_start_utc, duty_end_utc, max_allowed_hours) VALUES
(23, 2,  'PAIR-201', 'FLIGHT', '2026-12-22 06:30:00+00', '2026-12-22 14:30:00+00', 14.00),
(24, 6,  'PAIR-202', 'FLIGHT', '2026-12-25 08:30:00+00', '2026-12-25 14:30:00+00', 14.00),
(25, 17, 'PAIR-203', 'FLIGHT', '2026-12-29 07:30:00+00', '2026-12-29 15:00:00+00', 14.00);

INSERT INTO assignment (assignment_id, leg_id, crew_id, duty_id, rank_code, assignment_role_type, status) VALUES
(23, 9,  2,  23, 'CPT', 'OPERATING', 'ACTIVE'), -- Capt. Hany (MED-CL1 expires Dec 18, flight Dec 22)
(24, 10, 6,  24, 'FO',  'OPERATING', 'ACTIVE'), -- FO. Omar (TR-B77W expires Dec 20, flight Dec 25)
(25, 11, 17, 25, 'FA',  'OPERATING', 'ACTIVE'); -- FA. Khaled (TR-B77W expires Dec 28, flight Dec 29)

ALTER TABLE assignment ENABLE TRIGGER trg_validate_assignment_legality;

SELECT setval('crew_rostering.duty_period_duty_id_seq', 25);
SELECT setval('crew_rostering.assignment_assignment_id_seq', 25);

-- ============================================================================
-- 12. ABSENCE (15 records across SICK, ANNUAL_LEAVE, EMERGENCY, SUSPENSION)
-- ============================================================================
INSERT INTO absence (absence_id, crew_id, absence_type, start_utc, end_utc, notes) VALUES
(1,  15, 'SICK',         '2026-12-14 00:00:00+00', '2026-12-15 23:59:59+00', 'Acute flu reported 6h before MS799 (invalidated Leg 5)'),
(2,  4,  'ANNUAL_LEAVE', '2026-12-20 00:00:00+00', '2026-12-27 23:59:59+00', 'Approved annual leave'),
(3,  20, 'ANNUAL_LEAVE', '2026-12-01 00:00:00+00', '2026-12-31 23:59:59+00', 'Extended family leave'),
(4,  10, 'SICK',         '2026-12-10 06:00:00+00', '2026-12-11 22:00:00+00', 'Recovered prior to LHR standby'),
(5,  13, 'EMERGENCY',    '2026-12-18 00:00:00+00', '2026-12-19 23:59:59+00', 'Family emergency leave'),
(6,  11, 'ANNUAL_LEAVE', '2026-12-24 00:00:00+00', '2026-12-30 23:59:59+00', 'Year-end holiday block'),
(7,  16, 'SICK',         '2026-12-21 00:00:00+00', '2026-12-22 23:59:59+00', 'Dental surgery recovery'),
(8,  5,  'ANNUAL_LEAVE', '2026-12-26 00:00:00+00', '2026-12-31 23:59:59+00', 'Scheduled winter vacation'),
(9,  9,  'SICK',         '2026-12-23 00:00:00+00', '2026-12-24 23:59:59+00', 'Migraine medical certificate logged'),
(10, 18, 'EMERGENCY',    '2026-12-27 00:00:00+00', '2026-12-28 23:59:59+00', 'Personal emergency'),
(11, 19, 'ANNUAL_LEAVE', '2026-12-28 00:00:00+00', '2026-12-31 23:59:59+00', 'Approved annual leave'),
(12, 14, 'SICK',         '2026-12-29 00:00:00+00', '2026-12-30 23:59:59+00', 'Post-pairing fatigue recovery'),
(13, 3,  'ANNUAL_LEAVE', '2026-12-28 00:00:00+00', '2026-12-31 23:59:59+00', 'Year-end leave'),
(14, 7,  'EMERGENCY',    '2026-12-26 00:00:00+00', '2026-12-27 23:59:59+00', 'Urgent passport renewal'),
(15, 8,  'ANNUAL_LEAVE', '2026-12-29 00:00:00+00', '2026-12-31 23:59:59+00', 'Scheduled rest leave');

SELECT setval('crew_rostering.absence_absence_id_seq', 15);

-- ============================================================================
-- 13. CREW_SWAP (15 records — including EDGE CASE 4: Chained Swaps & Rejections)
-- ============================================================================
INSERT INTO crew_swap (swap_id, original_assignment_id, target_crew_id, requested_at_utc, status, decision_note) VALUES
-- EDGE CASE 4: Chained swap on Leg 1 CPT slot (Assignment 1 -> Crew 3 Approved, then Assignment 2 -> Crew 4 Pending)
(1,  1,  3,  '2026-12-10 09:00:00+00', 'APPROVED', 'Approved: Capt. Tarek swapped Leg 1 CPT slot to Capt. Nadia'),
(2,  2,  4,  '2026-12-10 14:30:00+00', 'PENDING',  'Chained swap: Capt. Nadia requests onward transfer to Capt. Karim (DXB base)'),

-- Rejected swap due to aircraft qualification mismatch
(3,  3,  9,  '2026-12-10 11:00:00+00', 'REJECTED', 'Rejected: FO. Rami holds A320 only; lacks B77W type rating'),

-- Rejected swap due to <12h rest rule violation
(4,  8,  7,  '2026-12-11 08:15:00+00', 'REJECTED', 'Rejected: Target crew has only 2.5h rest before departure'),

-- Pending & historical swap audit trail across remaining assignments
(5,  6,  19, '2026-12-10 12:00:00+00', 'PENDING',  'FA. Mariam requested swap with FA. Amr for Leg 1'),
(6,  4,  12, '2026-12-10 13:20:00+00', 'REJECTED', 'Rejected: Purser Dina already rostered on overlapping pairing'),
(7,  10, 16, '2026-12-11 10:00:00+00', 'PENDING',  'FA. Amr requested swap with FA. Mariam on Leg 3'),
(8,  12, 6,  '2026-12-11 15:00:00+00', 'PENDING',  'FO. Salma requested swap with FO. Omar on Leg 5'),
(9,  15, 19, '2026-12-12 07:00:00+00', 'APPROVED', 'Approved: Cabin shift adjustment verified'),
(10, 16, 1,  '2026-12-12 09:30:00+00', 'REJECTED', 'Rejected: Capt. Tarek lacks A320 type rating'),
(11, 17, 8,  '2026-12-12 11:45:00+00', 'REJECTED', 'Rejected: FO. Salma lacks A320 type rating'),
(12, 18, 11, '2026-12-12 16:00:00+00', 'REJECTED', 'Rejected: Purser Mona lacks A320 type rating'),
(13, 19, 15, '2026-12-13 08:00:00+00', 'REJECTED', 'Rejected: FA. Nourhan lacks A320 type rating'),
(14, 20, 1,  '2026-12-14 10:00:00+00', 'REJECTED', 'Rejected: Capt. Tarek lacks A333 type rating'),
(15, 21, 7,  '2026-12-14 12:30:00+00', 'REJECTED', 'Rejected: FO. Youssef lacks A333 type rating');

SELECT setval('crew_rostering.crew_swap_swap_id_seq', 15);


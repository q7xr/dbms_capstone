-- ============================================================================
-- Project 3: Smart Office Seat & Co-working Space Allocation System
-- File: sql/03_seed_data.sql
-- Purpose: Idempotent, meaningful seed dataset (500+ total records across OLTP & Mart)
-- ============================================================================

USE smart_workspace_db;

-- 1. Departments (6)
INSERT IGNORE INTO department (dept_id, dept_code, dept_name, cost_center) VALUES
(1, 'ENG',   'Platform Engineering',     'CC-1010'),
(2, 'DATA',  'Data Science & AI',        'CC-1020'),
(3, 'CYBER', 'Cyber Security Ops',       'CC-1030'),
(4, 'PROD',  'Product & Design',         'CC-1040'),
(5, 'OPS',   'Workplace & Facilities',   'CC-1050'),
(6, 'EXEC',  'Executive Leadership',     'CC-1000');

-- 2. Employees (30, with reporting hierarchy & all 5 stakeholder roles)
INSERT IGNORE INTO employee (emp_id, emp_code, full_name, email, dept_id, manager_id, emp_role, badge_number, is_active) VALUES
(1,  'EMP-001', 'Aarav Sharma',      'aarav.sharma@smartoffice.io',     1, NULL, 'MANAGEMENT',       'BDG-1001', 1),
(2,  'EMP-002', 'Priya Nair',        'priya.nair@smartoffice.io',       2, 1,    'MANAGEMENT',       'BDG-1002', 1),
(3,  'EMP-003', 'Rohan Verma',       'rohan.verma@smartoffice.io',      5, 1,    'OFFICE_ADMIN',     'BDG-1003', 1),
(4,  'EMP-004', 'Ananya Iyer',       'ananya.iyer@smartoffice.io',      5, 3,    'FACILITY_MANAGER', 'BDG-1004', 1),
(5,  'EMP-005', 'Vikram Rathore',    'vikram.rathore@smartoffice.io',   5, 3,    'SECURITY_STAFF',   'BDG-1005', 1),
(6,  'EMP-006', 'Neha Kulkarni',     'neha.kulkarni@smartoffice.io',    1, 1,    'EMPLOYEE',         'BDG-1006', 1),
(7,  'EMP-007', 'Siddharth Menon',   'siddharth.menon@smartoffice.io',  1, 6,    'EMPLOYEE',         'BDG-1007', 1),
(8,  'EMP-008', 'Kavya Reddy',       'kavya.reddy@smartoffice.io',      1, 6,    'EMPLOYEE',         'BDG-1008', 1),
(9,  'EMP-009', 'Arjun Mehta',       'arjun.mehta@smartoffice.io',      1, 6,    'EMPLOYEE',         'BDG-1009', 1),
(10, 'EMP-010', 'Ishita Banerjee',   'ishita.banerjee@smartoffice.io',  2, 2,    'EMPLOYEE',         'BDG-1010', 1),
(11, 'EMP-011', 'Devansh Patel',     'devansh.patel@smartoffice.io',    2, 2,    'EMPLOYEE',         'BDG-1011', 1),
(12, 'EMP-012', 'Meera Krishnan',    'meera.krishnan@smartoffice.io',   2, 2,    'EMPLOYEE',         'BDG-1012', 1),
(13, 'EMP-013', 'Kabir Malhotra',    'kabir.malhotra@smartoffice.io',   3, 1,    'EMPLOYEE',         'BDG-1013', 1),
(14, 'EMP-014', 'Rhea Deshmukh',     'rhea.deshmukh@smartoffice.io',    3, 13,   'EMPLOYEE',         'BDG-1014', 1),
(15, 'EMP-015', 'Aditya Joshi',      'aditya.joshi@smartoffice.io',     3, 13,   'EMPLOYEE',         'BDG-1015', 1),
(16, 'EMP-016', 'Sneha Gupta',       'sneha.gupta@smartoffice.io',      4, 1,    'EMPLOYEE',         'BDG-1016', 1),
(17, 'EMP-017', 'Karan Kapoor',      'karan.kapoor@smartoffice.io',     4, 16,   'EMPLOYEE',         'BDG-1017', 1),
(18, 'EMP-018', 'Pooja Saxena',      'pooja.saxena@smartoffice.io',     4, 16,   'EMPLOYEE',         'BDG-1018', 1),
(19, 'EMP-019', 'Nikhil Rao',        'nikhil.rao@smartoffice.io',       1, 6,    'EMPLOYEE',         'BDG-1019', 1),
(20, 'EMP-020', 'Tanvi Bhatia',      'tanvi.bhatia@smartoffice.io',     2, 2,    'EMPLOYEE',         'BDG-1020', 1),
(21, 'EMP-021', 'Harshvardhan Roy',  'harsh.roy@smartoffice.io',        5, 4,    'FACILITY_MANAGER', 'BDG-1021', 1),
(22, 'EMP-022', 'Divya Nambiar',     'divya.nambiar@smartoffice.io',    5, 3,    'SECURITY_STAFF',   'BDG-1022', 1),
(23, 'EMP-023', 'Pranav Tiwari',     'pranav.tiwari@smartoffice.io',    1, 6,    'EMPLOYEE',         'BDG-1023', 1),
(24, 'EMP-024', 'Shruti Chatterjee', 'shruti.c@smartoffice.io',         4, 16,   'EMPLOYEE',         'BDG-1024', 1),
(25, 'EMP-025', 'Varun Sengupta',    'varun.sengupta@smartoffice.io',   3, 13,   'EMPLOYEE',         'BDG-1025', 1),
(26, 'EMP-026', 'Nandini Bose',      'nandini.bose@smartoffice.io',     6, 1,    'MANAGEMENT',       'BDG-1026', 1),
(27, 'EMP-027', 'Gaurav Chauhan',    'gaurav.chauhan@smartoffice.io',   1, 6,    'EMPLOYEE',         'BDG-1027', 1),
(28, 'EMP-028', 'Aditi Hegde',       'aditi.hegde@smartoffice.io',      2, 2,    'EMPLOYEE',         'BDG-1028', 1),
(29, 'EMP-029', 'Manish Agarwal',    'manish.agarwal@smartoffice.io',   4, 16,   'EMPLOYEE',         'BDG-1029', 1),
(30, 'EMP-030', 'Inactive Former',   'former.user@smartoffice.io',      1, 6,    'EMPLOYEE',         'BDG-1030', 0);

-- 3. Offices (3)
INSERT IGNORE INTO office (office_id, office_code, office_name, city, timezone, address, is_active) VALUES
(1, 'BLR-HQ',   'Bengaluru Innovation Campus', 'Bengaluru', 'Asia/Kolkata', 'Outer Ring Road, Bellandur, Bengaluru 560103', 1),
(2, 'HYD-TECH', 'Hyderabad Cyber Towers',      'Hyderabad', 'Asia/Kolkata', 'HITEC City Phase 2, Madhapur, Hyderabad 500081', 1),
(3, 'PUN-HUB',  'Pune Smart Co-Work Hub',      'Pune',      'Asia/Kolkata', 'Baner Tech Park, Balewadi, Pune 411045', 1);

-- 4. Floors (6)
INSERT IGNORE INTO floor (floor_id, office_id, floor_number, floor_name, total_area_sqft) VALUES
(1, 1, 1, 'BLR Level 1 - Open Flex & Townhall', 24000),
(2, 1, 2, 'BLR Level 2 - Focus & Labs',         22000),
(3, 2, 1, 'HYD Level 1 - Engineering Bay',      18000),
(4, 2, 2, 'HYD Level 2 - Executive & Board',    16000),
(5, 3, 1, 'PUN Level 1 - Studio Co-work',       14000),
(6, 3, 2, 'PUN Level 2 - Training Wing',        14000);

-- 5. Workspace Zones (12)
INSERT IGNORE INTO workspace_zone (zone_id, floor_id, zone_code, zone_name, zone_category, max_occupancy) VALUES
(1,  1, 'BLR-F1-FLEX',  'Bengaluru Flex Hot-Desk Bay',     'HOT_DESK',      40),
(2,  1, 'BLR-F1-MEET',  'Bengaluru Townhall & Pods',       'MEETING_SUITE', 60),
(3,  2, 'BLR-F2-QUIET', 'Bengaluru Deep Focus Wing',       'QUIET_FOCUS',   25),
(4,  2, 'BLR-F2-COLLAB','Bengaluru Agile Collab Zone',     'COLLABORATION', 35),
(5,  3, 'HYD-F1-FLEX',  'Hyderabad Hot-Desk Floor',        'HOT_DESK',      30),
(6,  3, 'HYD-F1-COLLAB','Hyderabad Scrum Pods',            'COLLABORATION', 25),
(7,  4, 'HYD-F2-EXEC',  'Hyderabad Boardroom Suite',       'EXECUTIVE',     40),
(8,  4, 'HYD-F2-QUIET', 'Hyderabad Quiet Cabins',          'QUIET_FOCUS',   15),
(9,  5, 'PUN-F1-FLEX',  'Pune Open Co-work Desk Bay',      'HOT_DESK',      25),
(10, 5, 'PUN-F1-MEET',  'Pune Client Meeting Zone',        'MEETING_SUITE', 30),
(11, 6, 'PUN-F2-TRAIN', 'Pune Training & Workshop Wing',   'COLLABORATION', 45),
(12, 6, 'PUN-F2-QUIET', 'Pune Solo Focus Pods',            'QUIET_FOCUS',   12);

-- 6. Workspace Resources (45 total: 30 Desks + 15 Rooms, including DESK-102 & >=20-cap Rooms)
INSERT IGNORE INTO workspace_resource (resource_id, zone_id, resource_code, resource_name, resource_type, status, is_bookable) VALUES
-- Desks 1..30
(1,  1,  'DESK-101', 'BLR Flex Desk 101',          'DESK', 'ACTIVE',      1),
(2,  1,  'DESK-102', 'BLR Flex Desk 102',          'DESK', 'ACTIVE',      1),
(3,  1,  'DESK-103', 'BLR Flex Desk 103',          'DESK', 'ACTIVE',      1),
(4,  1,  'DESK-104', 'BLR Flex Desk 104',          'DESK', 'ACTIVE',      1),
(5,  1,  'DESK-105', 'BLR Standing Desk 105',      'DESK', 'ACTIVE',      1),
(6,  1,  'DESK-106', 'BLR Standing Desk 106',      'DESK', 'ACTIVE',      1),
(7,  3,  'DESK-107', 'BLR Quiet Desk 107',         'DESK', 'ACTIVE',      1),
(8,  3,  'DESK-108', 'BLR Quiet Desk 108',         'DESK', 'ACTIVE',      1),
(9,  3,  'DESK-109', 'BLR Quiet Desk 109',         'DESK', 'ACTIVE',      1),
(10, 3,  'DESK-110', 'BLR Accessible Desk 110',    'DESK', 'ACTIVE',      1),
(11, 4,  'DESK-111', 'BLR Collab Desk 111',        'DESK', 'ACTIVE',      1),
(12, 4,  'DESK-112', 'BLR Collab Desk 112',        'DESK', 'ACTIVE',      1),
(13, 5,  'DESK-113', 'HYD Flex Desk 113',          'DESK', 'ACTIVE',      1),
(14, 5,  'DESK-114', 'HYD Flex Desk 114',          'DESK', 'ACTIVE',      1),
(15, 5,  'DESK-115', 'HYD Flex Desk 115',          'DESK', 'ACTIVE',      1),
(16, 5,  'DESK-116', 'HYD Standing Desk 116',      'DESK', 'ACTIVE',      1),
(17, 5,  'DESK-117', 'HYD Standing Desk 117',      'DESK', 'ACTIVE',      1),
(18, 6,  'DESK-118', 'HYD Collab Desk 118',        'DESK', 'ACTIVE',      1),
(19, 6,  'DESK-119', 'HYD Collab Desk 119',        'DESK', 'ACTIVE',      1),
(20, 8,  'DESK-120', 'HYD Quiet Desk 120',         'DESK', 'ACTIVE',      1),
(21, 8,  'DESK-121', 'HYD Quiet Desk 121',         'DESK', 'ACTIVE',      1),
(22, 9,  'DESK-122', 'PUN Open Desk 122',          'DESK', 'ACTIVE',      1),
(23, 9,  'DESK-123', 'PUN Open Desk 123',          'DESK', 'ACTIVE',      1),
(24, 9,  'DESK-124', 'PUN Open Desk 124',          'DESK', 'ACTIVE',      1),
(25, 9,  'DESK-125', 'PUN Standing Desk 125',      'DESK', 'ACTIVE',      1),
(26, 9,  'DESK-126', 'PUN Accessible Desk 126',    'DESK', 'ACTIVE',      1),
(27, 12, 'DESK-127', 'PUN Focus Desk 127',         'DESK', 'ACTIVE',      1),
(28, 12, 'DESK-128', 'PUN Focus Desk 128',         'DESK', 'ACTIVE',      1),
(29, 12, 'DESK-129', 'PUN Focus Desk 129',         'DESK', 'ACTIVE',      1),
(30, 1,  'DESK-130', 'BLR Dock Repair Desk 130',   'DESK', 'MAINTENANCE', 0),
-- Rooms 31..45 (Includes 4 rooms with capacity >= 20)
(31, 2,  'ROOM-101', 'BLR Townhall Alpha',         'ROOM', 'ACTIVE',      1),
(32, 7,  'ROOM-102', 'HYD Boardroom Zenith',       'ROOM', 'ACTIVE',      1),
(33, 11, 'ROOM-201', 'PUN Training Lab Omega',     'ROOM', 'ACTIVE',      1),
(34, 4,  'ROOM-202', 'BLR Design Summit Hall',     'ROOM', 'ACTIVE',      1),
(35, 2,  'ROOM-203', 'BLR Sprint Room Orion',      'ROOM', 'ACTIVE',      1),
(36, 2,  'ROOM-204', 'BLR Huddle Pod Nova',        'ROOM', 'ACTIVE',      1),
(37, 4,  'ROOM-205', 'BLR War Room Titan',         'ROOM', 'ACTIVE',      1),
(38, 6,  'ROOM-206', 'HYD Scrum Room Vega',        'ROOM', 'ACTIVE',      1),
(39, 6,  'ROOM-207', 'HYD Huddle Pod Lyra',        'ROOM', 'ACTIVE',      1),
(40, 7,  'ROOM-208', 'HYD Exec Cabin Crest',       'ROOM', 'ACTIVE',      1),
(41, 8,  'ROOM-209', 'HYD Soundproof Booth',       'ROOM', 'ACTIVE',      1),
(42, 10, 'ROOM-301', 'PUN Client Suite Horizon',   'ROOM', 'ACTIVE',      1),
(43, 10, 'ROOM-302', 'PUN Huddle Pod Pulse',       'ROOM', 'ACTIVE',      1),
(44, 11, 'ROOM-303', 'PUN Collaboration Studio',   'ROOM', 'ACTIVE',      1),
(45, 10, 'ROOM-305', 'PUN AV Upgrade Room 305',    'ROOM', 'MAINTENANCE', 0);

-- 7. Subtype DESK (30)
INSERT IGNORE INTO desk (resource_id, resource_type, desk_type, has_docking_station, is_near_window) VALUES
(1,  'DESK', 'HOT_DESK',        1, 1),
(2,  'DESK', 'HOT_DESK',        1, 1),
(3,  'DESK', 'HOT_DESK',        1, 0),
(4,  'DESK', 'HOT_DESK',        1, 0),
(5,  'DESK', 'STANDING_DESK',   1, 1),
(6,  'DESK', 'STANDING_DESK',   1, 0),
(7,  'DESK', 'DEDICATED',       1, 1),
(8,  'DESK', 'DEDICATED',       1, 0),
(9,  'DESK', 'HOT_DESK',        1, 0),
(10, 'DESK', 'ACCESSIBLE_DESK', 1, 1),
(11, 'DESK', 'HOT_DESK',        1, 0),
(12, 'DESK', 'HOT_DESK',        1, 1),
(13, 'DESK', 'HOT_DESK',        1, 1),
(14, 'DESK', 'HOT_DESK',        1, 0),
(15, 'DESK', 'HOT_DESK',        0, 0),
(16, 'DESK', 'STANDING_DESK',   1, 1),
(17, 'DESK', 'STANDING_DESK',   1, 0),
(18, 'DESK', 'HOT_DESK',        1, 0),
(19, 'DESK', 'HOT_DESK',        1, 1),
(20, 'DESK', 'DEDICATED',       1, 1),
(21, 'DESK', 'HOT_DESK',        1, 0),
(22, 'DESK', 'HOT_DESK',        1, 1),
(23, 'DESK', 'HOT_DESK',        1, 0),
(24, 'DESK', 'HOT_DESK',        0, 0),
(25, 'DESK', 'STANDING_DESK',   1, 1),
(26, 'DESK', 'ACCESSIBLE_DESK', 1, 1),
(27, 'DESK', 'HOT_DESK',        1, 1),
(28, 'DESK', 'HOT_DESK',        1, 0),
(29, 'DESK', 'DEDICATED',       1, 0),
(30, 'DESK', 'HOT_DESK',        0, 0);

-- 8. Subtype ROOM (15)
INSERT IGNORE INTO room (resource_id, resource_type, room_category, capacity, requires_approval) VALUES
(31, 'ROOM', 'CONFERENCE_HALL', 30, 1),
(32, 'ROOM', 'CONFERENCE_HALL', 24, 1),
(33, 'ROOM', 'TRAINING_LAB',    22, 1),
(34, 'ROOM', 'CONFERENCE_HALL', 20, 0),
(35, 'ROOM', 'MEETING_ROOM',    12, 0),
(36, 'ROOM', 'HUDDLE_POD',       4, 0),
(37, 'ROOM', 'MEETING_ROOM',    14, 0),
(38, 'ROOM', 'MEETING_ROOM',    10, 0),
(39, 'ROOM', 'HUDDLE_POD',       4, 0),
(40, 'ROOM', 'CABIN',            6, 1),
(41, 'ROOM', 'HUDDLE_POD',       2, 0),
(42, 'ROOM', 'MEETING_ROOM',    16, 0),
(43, 'ROOM', 'HUDDLE_POD',       4, 0),
(44, 'ROOM', 'TRAINING_LAB',    18, 0),
(45, 'ROOM', 'MEETING_ROOM',     8, 0);

-- 9. Amenities (12)
INSERT IGNORE INTO amenity (amenity_id, amenity_code, amenity_name, category) VALUES
(1,  'DUAL_MON',    'Dual 27-inch 4K Monitors',      'COMPUTE_DISPLAY'),
(2,  'DOCK_USBC',   'USB-C 100W Thunderbolt Dock',   'CONNECTIVITY'),
(3,  'ERG_CHAIR',   'Ergonomic Mesh Task Chair',     'ERGONOMICS'),
(4,  'STAND_FRAME', 'Motorized Sit-Stand Frame',     'ERGONOMICS'),
(5,  'CONF_4K',     '4K PTZ Video Conferencing Bar', 'AV_CONFERENCING'),
(6,  'WHITEBOARD',  'Magnetic Glass Whiteboard',     'AV_CONFERENCING'),
(7,  'SMART_TV',    '75-inch Interactive Smart TV',  'AV_CONFERENCING'),
(8,  'SOUNDPROOF',  'Acoustic Soundproofing Panel',  'ERGONOMICS'),
(9,  'WEBCAM_PRO',  'Studio Ring Light & Webcam',    'AV_CONFERENCING'),
(10, 'POE_ETH',     'Gigabit PoE+ Wired Ethernet',   'CONNECTIVITY'),
(11, 'PROJ_HD',     'Ceiling Laser Projector',       'AV_CONFERENCING'),
(12, 'ACCESS_WIDE', 'Wheelchair-Accessible Clearance','ACCESSIBILITY');

-- 10. Resource_Amenity Mappings (~92 mappings)
INSERT IGNORE INTO resource_amenity (resource_id, amenity_id, quantity, notes) VALUES
(1,1,1,'Dell UltraSharp'),(1,2,1,NULL),(1,3,1,NULL),(1,10,1,NULL),
(2,1,1,'Calibrated pair'),(2,2,1,'100W PD'),(2,3,1,NULL),(2,10,1,NULL),
(3,1,1,NULL),(3,2,1,NULL),(3,3,1,NULL),
(4,2,1,NULL),(4,3,1,NULL),
(5,1,1,NULL),(5,2,1,NULL),(5,3,1,NULL),(5,4,1,'Memory presets'),
(6,1,1,NULL),(6,2,1,NULL),(6,4,1,NULL),
(7,1,1,NULL),(7,2,1,NULL),(7,3,1,NULL),(7,8,1,'Quiet partition'),
(8,1,1,NULL),(8,2,1,NULL),(8,8,1,NULL),
(9,2,1,NULL),(9,3,1,NULL),
(10,1,1,NULL),(10,2,1,NULL),(10,3,1,NULL),(10,12,1,'92cm aisle'),
(11,1,1,NULL),(11,2,1,NULL),(11,9,1,NULL),
(12,1,1,NULL),(12,2,1,NULL),(12,3,1,NULL),
(13,1,1,NULL),(13,2,1,NULL),(13,3,1,NULL),
(14,2,1,NULL),(14,3,1,NULL),
(15,3,1,NULL),(15,10,1,NULL),
(16,1,1,NULL),(16,2,1,NULL),(16,4,1,NULL),
(17,2,1,NULL),(17,4,1,NULL),
(18,1,1,NULL),(18,2,1,NULL),
(19,2,1,NULL),(19,3,1,NULL),
(20,1,1,NULL),(20,8,1,NULL),
(21,2,1,NULL),(21,8,1,NULL),
(22,1,1,NULL),(22,2,1,NULL),
(23,2,1,NULL),(23,3,1,NULL),
(24,3,1,NULL),
(25,1,1,NULL),(25,4,1,NULL),
(26,2,1,NULL),(26,3,1,NULL),(26,12,1,'Accessible height'),
(27,1,1,NULL),(27,8,1,NULL),
(28,2,1,NULL),(28,8,1,NULL),
(29,1,1,NULL),(29,2,1,NULL),
-- Room amenities
(31,5,1,'Poly Studio X70'),(31,6,2,NULL),(31,7,2,NULL),(31,11,1,NULL),(31,12,1,NULL),
(32,5,1,'Logitech Rally Bar'),(32,6,1,NULL),(32,7,1,NULL),(32,8,1,NULL),
(33,6,2,NULL),(33,10,24,'Workstation drops'),(33,11,1,NULL),
(34,5,1,NULL),(34,6,2,NULL),(34,7,1,NULL),(34,12,1,NULL),
(35,5,1,NULL),(35,6,1,NULL),(35,7,1,NULL),
(36,6,1,NULL),(36,8,1,NULL),(36,9,1,NULL),
(37,5,1,NULL),(37,6,2,NULL),(37,7,1,NULL),
(38,5,1,NULL),(38,6,1,NULL),
(39,6,1,NULL),(39,8,1,NULL),
(40,5,1,NULL),(40,8,1,NULL),(40,3,6,NULL),
(41,8,1,'Phone booth'),(41,9,1,NULL),
(42,5,1,NULL),(42,6,1,NULL),(42,7,1,NULL),
(43,6,1,NULL),(43,8,1,NULL),
(44,6,2,NULL),(44,11,1,NULL);

-- 11. Bookings, Cancellations & Access Logs (Idempotent deterministic generator: 112 bookings)
DROP PROCEDURE IF EXISTS sp_seed_bookings_if_empty;
DELIMITER $$
CREATE PROCEDURE sp_seed_bookings_if_empty()
BEGIN
  DECLARE v_existing INT DEFAULT 0;
  DECLARE i INT DEFAULT 0;
  DECLARE v_res_id INT;
  DECLARE v_emp_id INT;
  DECLARE v_day_offset INT;
  DECLARE v_slot_hour INT;
  DECLARE v_duration_hrs INT;
  DECLARE v_start DATETIME;
  DECLARE v_end DATETIME;
  DECLARE v_status VARCHAR(20);
  DECLARE v_attendees INT;
  DECLARE v_cap INT;
  DECLARE v_new_bid BIGINT UNSIGNED;
  DECLARE v_verifier INT;

  SELECT COUNT(*) INTO v_existing FROM booking;
  IF v_existing = 0 THEN
    -- Seed 112 conflict-free bookings across past 14 days, today, and +2 days.
    -- Each iteration assigns a unique (day_offset, slot, resource) slot so zero overlaps occur.
    WHILE i < 112 DO
      -- Cycle through 43 active resources (1..29 desks, 31..44 rooms)
      SET v_res_id = ELT((i % 43) + 1,
        1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,
        31,32,33,34,35,36,37,38,39,40,41,42,43,44);

      -- Spread across 3 distinct day buckets per resource, keeping future test dates (e.g. 2026-12-15) completely free
      SET v_day_offset = -14 + FLOOR(i / 43) * 5 + (i % 4);
      -- Peak demand concentrated around 09:00, 10:00, 14:00, 16:00
      SET v_slot_hour = ELT((FLOOR(i / 43) % 4) + 1, 9, 11, 14, 16);
      -- Ensure non-overlapping 2-hour slots when same resource appears in multiple passes
      IF FLOOR(i / 43) = 0 THEN
        SET v_day_offset = -12 + (i % 5);
        SET v_slot_hour  = 10;
      ELSEIF FLOOR(i / 43) = 1 THEN
        SET v_day_offset = -6 + (i % 5);
        SET v_slot_hour  = 14;
      ELSE
        -- Third pass: today (day_offset = 0) and tomorrow (+1) for live availability & future bookings
        SET v_day_offset = IF(i % 3 = 0, 0, 1);
        SET v_slot_hour  = IF(i % 2 = 0, 10, 15);
        -- Keep ROOM-101 (31) and ROOM-202 (34) free at tomorrow 10:00-12:00 for Query 1 (capacity >= 20)
        IF v_day_offset = 1 AND v_res_id IN (31, 34) THEN
          SET v_slot_hour = 15;
        END IF;
      END IF;

      SET v_duration_hrs = 2;
      SET v_start = DATE_ADD(DATE_ADD(CURDATE(), INTERVAL v_day_offset DAY), INTERVAL v_slot_hour HOUR);
      SET v_end   = DATE_ADD(v_start, INTERVAL v_duration_hrs HOUR);

      -- Pick active employee 1..29 (never 30 inactive)
      SET v_emp_id = (i % 29) + 1;

      -- Attendee count compliant with DESK (1) vs ROOM (<= capacity)
      IF v_res_id <= 29 THEN
        SET v_attendees = 1;
      ELSE
        SELECT capacity INTO v_cap FROM room WHERE resource_id = v_res_id;
        SET v_attendees = LEAST(v_cap, 2 + (i % 5));
      END IF;

      -- Assign realistic lifecycle statuses
      IF v_day_offset > 0 THEN
        SET v_status = IF(i % 10 = 9, 'CANCELLED', 'CONFIRMED');
      ELSEIF v_day_offset = 0 THEN
        SET v_status = ELT((i % 4) + 1, 'CHECKED_IN', 'CONFIRMED', 'COMPLETED', 'CANCELLED');
      ELSE
        IF i % 9 = 0 THEN
          SET v_status = 'CANCELLED';
        ELSEIF i % 7 = 0 THEN
          SET v_status = 'NO_SHOW';
        ELSE
          SET v_status = 'COMPLETED';
        END IF;
      END IF;

      -- Insert booking (triggers check constraints & populate booking_audit_log)
      INSERT INTO booking (
        booking_ref, emp_id, resource_id, start_time, end_time,
        purpose, attendee_count, booking_status
      ) VALUES (
        CONCAT('BK-SEED-', LPAD(i + 1001, 4, '0')),
        v_emp_id,
        v_res_id,
        v_start,
        v_end,
        ELT((i % 6) + 1,
          'Sprint Engineering Work', 'Client Architecture Review', 'Deep Focus Modeling',
          'Security Incident Tabletop', 'Product Design Critique', 'Team Standup & Sync'),
        v_attendees,
        v_status
      );

      SET v_new_bid = LAST_INSERT_ID();
      SET v_verifier = IF(i % 2 = 0, 5, 22);

      IF v_status = 'CANCELLED' THEN
        INSERT INTO cancellation (booking_id, cancelled_by_emp_id, reason)
        VALUES (
          v_new_bid,
          v_emp_id,
          ELT((i % 4) + 1, 'Schedule shifted to remote', 'Meeting merged with townhall', 'Travel delay', 'Resource size changed')
        );
      ELSEIF v_status = 'COMPLETED' THEN
        INSERT INTO access_log (booking_id, emp_id, resource_id, check_in_time, check_out_time, access_method, verified_by_emp_id)
        VALUES (
          v_new_bid,
          v_emp_id,
          v_res_id,
          DATE_ADD(v_start, INTERVAL 4 MINUTE),
          DATE_SUB(v_end, INTERVAL 6 MINUTE),
          ELT((i % 3) + 1, 'BADGE_RFID', 'QR_MOBILE', 'SECURITY_DESK'),
          v_verifier
        );
      ELSEIF v_status = 'CHECKED_IN' THEN
        INSERT INTO access_log (booking_id, emp_id, resource_id, check_in_time, check_out_time, access_method, verified_by_emp_id)
        VALUES (
          v_new_bid,
          v_emp_id,
          v_res_id,
          DATE_ADD(v_start, INTERVAL 3 MINUTE),
          NULL,
          'BADGE_RFID',
          v_verifier
        );
      END IF;

      SET i = i + 1;
    END WHILE;

    -- Add 4 extra intentional NO_SHOW / unchecked CONFIRMED bookings in the past for Query 4
    INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
    VALUES
      ('BK-SEED-2001', 14, 18, DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 2 DAY), INTERVAL 16 HOUR), DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 2 DAY), INTERVAL 18 HOUR), 'Missed Sync', 1, 'NO_SHOW'),
      ('BK-SEED-2002', 19, 21, DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 3 DAY), INTERVAL 16 HOUR), DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 3 DAY), INTERVAL 18 HOUR), 'Missed Focus Block', 1, 'NO_SHOW'),
      ('BK-SEED-2003', 25, 24, DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 1 DAY), INTERVAL 16 HOUR), DATE_ADD(DATE_SUB(CURDATE(), INTERVAL 1 DAY), INTERVAL 18 HOUR), 'Pending Sweep No-Show', 1, 'CONFIRMED');
  END IF;
END$$
DELIMITER ;

CALL sp_seed_bookings_if_empty();
DROP PROCEDURE IF EXISTS sp_seed_bookings_if_empty;

-- Refresh Star Schema Utilization Mart for seeded horizon
CALL sp_refresh_utilization_mart(DATE_SUB(CURDATE(), INTERVAL 21 DAY), DATE_ADD(CURDATE(), INTERVAL 7 DAY));

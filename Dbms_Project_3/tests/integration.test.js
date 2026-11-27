const { describe, it, before, after } = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');

const { createApp } = require('../src/app');
const { getMysqlPool, createIsolatedConnection, closeMysqlPool } = require('../src/config/mysql');
const { getMongoDb, closeMongo } = require('../src/config/mongo');
const bookingService = require('../src/services/bookingService');
const securityService = require('../src/services/securityService');

describe('SmartSpace DBMS Capstone Integration Suite (Real MySQL + MongoDB)', () => {
  let server;
  let baseUrl;
  const createdBookingIds = [];

  before(async () => {
    const app = createApp();
    await new Promise((resolve) => {
      server = http.createServer(app);
      server.listen(0, '127.0.0.1', () => {
        const addr = server.address();
        baseUrl = `http://127.0.0.1:${addr.port}`;
        resolve();
      });
    });
  });

  after(async () => {
    // Isolated cleanup: remove ONLY rows created during this test run, preserving seeded demo data!
    const pool = getMysqlPool();
    if (createdBookingIds.length > 0) {
      await pool.query('DELETE FROM booking WHERE booking_id IN (?)', [createdBookingIds]);
    }
    await pool.query("DELETE FROM booking WHERE booking_ref LIKE 'BK-TEST-%'");

    const db = await getMongoDb();
    await db.collection('workspace_profiles').updateOne(
      { resourceCode: 'DESK-102' },
      { $pull: { maintenanceHistory: { technician: 'IntegrationTest' } } }
    );

    if (server) {
      await new Promise((resolve) => server.close(resolve));
    }
    await closeMysqlPool();
    await closeMongo();
  });

  it('1. Seeded data integrity: 17 tables & 200+ persisted OLTP records in MySQL', async () => {
    const pool = getMysqlPool();
    const [[res]] = await pool.query(`
      SELECT
        (SELECT COUNT(*) FROM employee) AS empCount,
        (SELECT COUNT(*) FROM workspace_resource) AS resCount,
        (SELECT COUNT(*) FROM booking) AS bkCount,
        (SELECT COUNT(*) FROM access_log) AS alCount
    `);
    assert.ok(res.empCount >= 30);
    assert.ok(res.resCount >= 45);
    assert.ok(res.bkCount >= 100);
    assert.ok(res.alCount >= 30);
  });

  it('2. Positive & Negative constraints: rejects end_time <= start_time, inactive employee, and over-capacity', async () => {
    // Negative A: invalid time interval
    await assert.rejects(
      () => bookingService.createBooking({
        empId: 1,
        resourceId: 2,
        startTime: '2026-12-21 14:00:00',
        endTime: '2026-12-21 12:00:00',
        purpose: 'Invalid interval test',
        attendeeCount: 1
      }),
      (err) => err.sqlState === '45000'
    );

    // Negative B: inactive employee EMP-030 (emp_id = 30)
    await assert.rejects(
      () => bookingService.createBooking({
        empId: 30,
        resourceId: 2,
        startTime: '2026-12-21 10:00:00',
        endTime: '2026-12-21 11:00:00',
        purpose: 'Inactive user test',
        attendeeCount: 1
      }),
      (err) => err.sqlState === '45000'
    );

    // Negative C: desk attendeeCount > 1 (BR-2)
    await assert.rejects(
      () => bookingService.createBooking({
        empId: 1,
        resourceId: 2,
        startTime: '2026-12-21 10:00:00',
        endTime: '2026-12-21 11:00:00',
        purpose: 'Desk capacity violation',
        attendeeCount: 3
      }),
      (err) => err.sqlState === '45000'
    );

    // Negative D: resource in MAINTENANCE (DESK-130, resource_id = 30)
    await assert.rejects(
      () => bookingService.createBooking({
        empId: 1,
        resourceId: 30,
        startTime: '2026-12-21 10:00:00',
        endTime: '2026-12-21 11:00:00',
        purpose: 'Maintenance resource test',
        attendeeCount: 1
      }),
      (err) => err.sqlState === '45000'
    );
  });

  it('3. ACID Transaction + Trigger Lifecycle: Create -> Check-In -> Check-Out -> Audit Log', async () => {
    const created = await bookingService.createBooking({
      empId: 6,
      resourceId: 3,
      startTime: '2026-12-23 09:00:00',
      endTime: '2026-12-23 11:00:00',
      purpose: 'Lifecycle Test',
      attendeeCount: 1
    });
    assert.ok(created.bookingId);
    createdBookingIds.push(created.bookingId);

    const checkIn = await bookingService.checkInBooking({ bookingId: created.bookingId, accessMethod: 'QR_MOBILE' });
    assert.equal(checkIn.newStatus, 'CHECKED_IN');

    const checkOut = await bookingService.checkOutBooking({ bookingId: created.bookingId });
    assert.equal(checkOut.newStatus, 'COMPLETED');

    const pool = getMysqlPool();
    const [audits] = await pool.query('SELECT action_type, new_status FROM booking_audit_log WHERE booking_id = ? ORDER BY audit_id', [created.bookingId]);
    assert.equal(audits.length, 3);
    assert.deepEqual(audits.map((a) => a.new_status), ['CONFIRMED', 'CHECKED_IN', 'COMPLETED']);
  });

  it('4. SAVEPOINT partial rollback preserves valid primary step while rolling back failed secondary step', async () => {
    const conn = await createIsolatedConnection();
    let keptId = null;
    try {
      await conn.beginTransaction();
      const [ins1] = await conn.query(
        `INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
         VALUES ('BK-TEST-SP-1', 7, 4, '2026-12-24 10:00:00', '2026-12-24 12:00:00', 'Savepoint Keep', 1, 'CONFIRMED')`
      );
      keptId = ins1.insertId;
      createdBookingIds.push(keptId);

      await conn.query('SAVEPOINT sp_after_primary');
      let secondaryFailed = false;
      try {
        // Fails BR-2: Desk 5 cannot take 4 attendees
        await conn.query(
          `INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
           VALUES ('BK-TEST-SP-2', 7, 5, '2026-12-24 10:00:00', '2026-12-24 12:00:00', 'Savepoint Fail', 4, 'CONFIRMED')`
        );
      } catch (err) {
        secondaryFailed = err.sqlState === '45000';
        await conn.query('ROLLBACK TO SAVEPOINT sp_after_primary');
      }
      assert.equal(secondaryFailed, true);
      await conn.commit();

      const [rows] = await conn.query('SELECT booking_ref FROM booking WHERE booking_id = ?', [keptId]);
      assert.equal(rows.length, 1);
      assert.equal(rows[0].booking_ref, 'BK-TEST-SP-1');
    } finally {
      await conn.end();
    }
  });

  it('5. Mandatory Two-Session Concurrency Test: Desk 102 A(10-12) commits, B(11-13) blocks & rolls back', async () => {
    const result = await bookingService.simulateTwoSessionDeskConflict({
      resourceCode: 'DESK-102',
      dateStr: '2026-12-15',
      cleanupAfter: true
    });
    assert.equal(result.sessionA.outcome, 'COMMITTED');
    assert.equal(result.sessionB.outcome, 'PREVENTED_ROLLBACK');
    assert.equal(result.sessionB.overlapCount, 1);
  });

  it('6. RBAC & SQL-Injection Prevention verification', async () => {
    const matrix = await securityService.verifyRbacMatrix();
    assert.equal(matrix.length, 4);
    assert.equal(matrix.find((r) => r.role === 'role_employee').deleteBookingBlocked, true);
    assert.equal(matrix.find((r) => r.role === 'role_employee').createOfficeBlocked, true);
    assert.equal(matrix.find((r) => r.role === 'role_facility_mgr').deleteBookingBlocked, true);
    assert.equal(matrix.find((r) => r.role === 'role_security_staff').modifyRoomCapacityBlocked, true);
    assert.equal(matrix.find((r) => r.role === 'role_office_admin').globalDropDbBlocked, true);

    const sqli = await securityService.safeEmployeeAndResourceLookup("' OR '1'='1");
    assert.equal(sqli.employeesMatched, 0);
    assert.equal(sqli.resourcesMatched, 0);
  });

  it('7. MongoDB CRUD + Aggregation + Express API Health & Endpoints', async () => {
    const healthRes = await fetch(`${baseUrl}/api/health`);
    assert.equal(healthRes.status, 200);
    const health = await healthRes.json();
    assert.ok(health.mysql.ok);
    assert.ok(health.mongo.ok);

    const patchRes = await fetch(`${baseUrl}/api/workspaces/profiles/DESK-102`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        maintenanceEntry: { issue: 'Integration test verification', status: 'RESOLVED', technician: 'IntegrationTest' }
      })
    });
    assert.equal(patchRes.status, 200);
    const patched = await patchRes.json();
    assert.ok(patched.maintenanceHistory.some((m) => m.technician === 'IntegrationTest'));

    const insightsRes = await fetch(`${baseUrl}/api/analytics/mongo-insights`);
    assert.equal(insightsRes.status, 200);
    const insights = await insightsRes.json();
    assert.ok(insights.zoneEnvironment.length > 0);
    assert.ok(insights.featureTags.length > 0);
  });
});

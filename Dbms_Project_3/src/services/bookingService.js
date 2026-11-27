const { getMysqlPool, createIsolatedConnection } = require('../config/mysql');

async function listBookings({ status = null, limit = 50 } = {}) {
  const pool = getMysqlPool();
  const params = [];
  let whereClause = '';
  if (status) {
    whereClause = 'WHERE b.booking_status = ?';
    params.push(status);
  }
  params.push(Number(limit));

  const [rows] = await pool.query(
    `SELECT
      b.booking_id, b.booking_ref, b.emp_id, e.emp_code, e.full_name AS employee_name,
      b.resource_id, wr.resource_code, wr.resource_name, wr.resource_type,
      b.start_time, b.end_time, b.purpose, b.attendee_count, b.booking_status,
      al.check_in_time, al.check_out_time, al.access_method,
      c.reason AS cancellation_reason
    FROM booking b
    JOIN employee e ON e.emp_id = b.emp_id
    JOIN workspace_resource wr ON wr.resource_id = b.resource_id
    LEFT JOIN access_log al ON al.booking_id = b.booking_id
    LEFT JOIN cancellation c ON c.booking_id = b.booking_id
    ${whereClause}
    ORDER BY b.booking_id DESC
    LIMIT ?`,
    params
  );
  return rows;
}

/**
 * Creates a booking atomically via stored procedure sp_create_booking
 * (uses START TRANSACTION + FOR UPDATE pessimistic row lock + trigger validation).
 */
async function createBooking({ empId, resourceId, startTime, endTime, purpose, attendeeCount = 1 }) {
  const conn = await createIsolatedConnection();
  try {
    await conn.query(
      'CALL sp_create_booking(?, ?, ?, ?, ?, ?, @p_booking_id, @p_booking_ref, @p_status_msg)',
      [Number(empId), Number(resourceId), startTime, endTime, purpose, Number(attendeeCount)]
    );
    const [outRows] = await conn.query(
      'SELECT @p_booking_id AS bookingId, @p_booking_ref AS bookingRef, @p_status_msg AS statusMsg'
    );
    return outRows[0];
  } finally {
    await conn.end();
  }
}

async function cancelBooking({ bookingId, cancelledByEmpId, reason }) {
  const conn = await createIsolatedConnection();
  try {
    await conn.query(
      'CALL sp_cancel_booking(?, ?, ?, @p_result_msg)',
      [Number(bookingId), Number(cancelledByEmpId), reason || 'Cancelled via application']
    );
    const [outRows] = await conn.query('SELECT @p_result_msg AS resultMsg');
    return outRows[0];
  } finally {
    await conn.end();
  }
}

async function checkInBooking({ bookingId, accessMethod = 'BADGE_RFID', verifiedByEmpId = 5 }) {
  const conn = await createIsolatedConnection();
  try {
    await conn.beginTransaction();
    const [rows] = await conn.query(
      'SELECT booking_id, emp_id, resource_id, booking_status FROM booking WHERE booking_id = ? FOR UPDATE',
      [Number(bookingId)]
    );
    if (!rows.length) {
      throw new Error('Booking not found.');
    }
    const bk = rows[0];
    if (bk.booking_status !== 'CONFIRMED') {
      throw new Error(`Cannot check in booking in status ${bk.booking_status}.`);
    }

    await conn.query(
      `INSERT INTO access_log (booking_id, emp_id, resource_id, check_in_time, access_method, verified_by_emp_id)
       VALUES (?, ?, ?, NOW(), ?, ?)`,
      [bk.booking_id, bk.emp_id, bk.resource_id, accessMethod, Number(verifiedByEmpId)]
    );
    // trg_access_log_after_insert automatically updates booking.booking_status = 'CHECKED_IN'
    await conn.commit();
    return { bookingId: bk.booking_id, newStatus: 'CHECKED_IN' };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    await conn.end();
  }
}

async function checkOutBooking({ bookingId }) {
  const conn = await createIsolatedConnection();
  try {
    await conn.beginTransaction();
    const [logs] = await conn.query(
      'SELECT access_id FROM access_log WHERE booking_id = ? AND check_out_time IS NULL FOR UPDATE',
      [Number(bookingId)]
    );
    if (!logs.length) {
      throw new Error('No active check-in record found for this booking.');
    }
    await conn.query(
      'UPDATE access_log SET check_out_time = NOW() WHERE access_id = ?',
      [logs[0].access_id]
    );
    // trg_access_log_after_update automatically updates booking.booking_status = 'COMPLETED'
    await conn.commit();
    return { bookingId: Number(bookingId), newStatus: 'COMPLETED' };
  } catch (err) {
    await conn.rollback();
    throw err;
  } finally {
    await conn.end();
  }
}

async function runNoShowSweep(cutoffTime = null) {
  const conn = await createIsolatedConnection();
  try {
    const effectiveCutoff = cutoffTime || new Date().toISOString().slice(0, 19).replace('T', ' ');
    await conn.query('CALL sp_process_noshow_and_checkin_sweep(?, @p_swept)', [effectiveCutoff]);
    const [rows] = await conn.query('SELECT @p_swept AS sweptCount');
    return rows[0];
  } finally {
    await conn.end();
  }
}

/**
 * Real Two-Session Concurrency Demonstration (Section 8: Desk 102 A 10-12 vs B 11-13)
 * Uses two separate MySQL TCP connections with REPEATABLE READ + FOR UPDATE row locking.
 * Note: Cleans up only the temporary concurrency test booking inside an optional cleanup step
 *       unless persist=true is requested.
 */
async function simulateTwoSessionDeskConflict({
  resourceCode = 'DESK-102',
  dateStr = '2026-12-15',
  empAId = 1,
  empBId = 2,
  cleanupAfter = true
} = {}) {
  const pool = getMysqlPool();
  const [resRows] = await pool.query(
    'SELECT resource_id, resource_code FROM workspace_resource WHERE resource_code = ?',
    [resourceCode]
  );
  if (!resRows.length) throw new Error(`Resource ${resourceCode} not found.`);
  const resourceId = resRows[0].resource_id;

  const s1 = await createIsolatedConnection();
  const s2 = await createIsolatedConnection();
  const timeline = [];
  let createdBookingId = null;

  try {
    // Ensure clean slate for the demo slot
    await s1.query(
      `DELETE FROM booking WHERE resource_id = ? AND start_time >= ? AND end_time <= ? AND booking_ref LIKE 'BK-CONC-%'`,
      [resourceId, `${dateStr} 09:00:00`, `${dateStr} 14:00:00`]
    );

    await s1.query('SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ');
    await s2.query('SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ');

    await s1.beginTransaction();
    timeline.push({ session: 'Session-1 (Emp A)', event: 'START TRANSACTION (REPEATABLE READ), acquiring FOR UPDATE lock on ' + resourceCode });
    await s1.query('SELECT status, is_bookable FROM workspace_resource WHERE resource_id = ? FOR UPDATE', [resourceId]);
    timeline.push({ session: 'Session-1 (Emp A)', event: 'Acquired X-lock on ' + resourceCode + '; 0 overlaps for 10:00-12:00' });

    const refA = `BK-CONC-${Date.now()}`;
    const [insA] = await s1.query(
      `INSERT INTO booking (booking_ref, emp_id, resource_id, start_time, end_time, purpose, attendee_count, booking_status)
       VALUES (?, ?, ?, ?, ?, 'Concurrency Demo Session A', 1, 'CONFIRMED')`,
      [refA, empAId, resourceId, `${dateStr} 10:00:00`, `${dateStr} 12:00:00`]
    );
    createdBookingId = insA.insertId;
    timeline.push({ session: 'Session-1 (Emp A)', event: `Inserted uncommitted booking ${refA} (10:00-12:00); holding lock for 400ms` });

    // Launch Session 2 concurrently BEFORE Session 1 commits
    const s2Promise = (async () => {
      await s2.beginTransaction();
      timeline.push({ session: 'Session-2 (Emp B)', event: 'START TRANSACTION, requesting FOR UPDATE lock on ' + resourceCode + ' (will BLOCK until S1 commits)' });
      await s2.query('SELECT status, is_bookable FROM workspace_resource WHERE resource_id = ? FOR UPDATE', [resourceId]);
      timeline.push({ session: 'Session-2 (Emp B)', event: 'Lock acquired after S1 commit! Checking overlaps via locking read for 11:00-13:00...' });

      const [conflicts] = await s2.query(
        `SELECT COUNT(*) AS cnt FROM booking
         WHERE resource_id = ? AND booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
           AND start_time < ? AND end_time > ? FOR UPDATE`,
        [resourceId, `${dateStr} 13:00:00`, `${dateStr} 11:00:00`]
      );

      if (conflicts[0].cnt > 0) {
        await s2.rollback();
        timeline.push({ session: 'Session-2 (Emp B)', event: 'CONFLICT DETECTED (1 overlap) -> ROLLBACK executed cleanly. Double-booking prevented!' });
        return { outcome: 'PREVENTED_ROLLBACK', overlapCount: conflicts[0].cnt };
      }

      await s2.commit();
      return { outcome: 'UNEXPECTED_COMMIT', overlapCount: 0 };
    })();

    // Hold lock briefly so Session 2 genuinely blocks on InnoDB lock wait
    await new Promise((resolve) => setTimeout(resolve, 400));
    await s1.commit();
    timeline.push({ session: 'Session-1 (Emp A)', event: 'COMMITTED booking for 10:00-12:00 and released lock' });

    const s2Result = await s2Promise;

    if (cleanupAfter && createdBookingId) {
      await pool.query('DELETE FROM booking WHERE booking_id = ?', [createdBookingId]);
    }

    return {
      resourceCode,
      date: dateStr,
      sessionA: { window: '10:00-12:00', outcome: 'COMMITTED', bookingRef: refA },
      sessionB: { window: '11:00-13:00', ...s2Result },
      timeline
    };
  } finally {
    await s1.end();
    await s2.end();
  }
}

module.exports = {
  listBookings,
  createBooking,
  cancelBooking,
  checkInBooking,
  checkOutBooking,
  runNoShowSweep,
  simulateTwoSessionDeskConflict
};

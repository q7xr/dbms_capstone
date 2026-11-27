const config = require('../config/env');
const { getMysqlPool, createIsolatedConnection } = require('../config/mysql');

/**
 * Demonstrates SQL-injection-safe parameterized lookup.
 * An attacker input like `' OR '1'='1` is treated strictly as a literal string parameter.
 */
async function safeEmployeeAndResourceLookup(searchTerm) {
  const pool = getMysqlPool();
  const likePattern = `%${String(searchTerm || '').trim()}%`;

  const [employees] = await pool.query(
    `SELECT emp_id, emp_code, full_name, email, emp_role, is_active
     FROM employee
     WHERE emp_code LIKE ? OR full_name LIKE ? OR email LIKE ?
     ORDER BY emp_id LIMIT 20`,
    [likePattern, likePattern, likePattern]
  );

  const [resources] = await pool.query(
    `SELECT resource_id, resource_code, resource_name, resource_type, status
     FROM workspace_resource
     WHERE resource_code LIKE ? OR resource_name LIKE ?
     ORDER BY resource_id LIMIT 20`,
    [likePattern, likePattern]
  );

  return {
    queryMode: 'PARAMETERIZED_PREPARED_STATEMENT',
    sanitizedInputEcho: String(searchTerm || ''),
    employeesMatched: employees.length,
    resourcesMatched: resources.length,
    employees,
    resources
  };
}

/**
 * Verifies real MySQL 8.0 RBAC enforcement across the 4 stakeholder roles.
 */
async function verifyRbacMatrix() {
  const results = [];

  // 1. Employee role: allowed SELECT + sp_create_booking, denied DELETE on booking & INSERT on office
  const empConn = await createIsolatedConnection(config.mysql.roles.employee);
  try {
    const [avail] = await empConn.query('SELECT COUNT(*) AS cnt FROM vw_current_resource_availability');
    let deleteBlocked = false;
    try {
      await empConn.query('DELETE FROM booking WHERE booking_id = -1');
    } catch (err) {
      deleteBlocked = err.code === 'ER_TABLEACCESS_DENIED_ERROR' || err.errno === 1142;
    }
    let officeInsertBlocked = false;
    try {
      await empConn.query("INSERT INTO office (office_code, office_name, city, address) VALUES ('X','X','X','X')");
    } catch (err) {
      officeInsertBlocked = err.code === 'ER_TABLEACCESS_DENIED_ERROR' || err.errno === 1142;
    }
    results.push({
      role: 'role_employee',
      user: config.mysql.roles.employee.user,
      allowedReadCount: avail[0].cnt,
      deleteBookingBlocked: deleteBlocked,
      createOfficeBlocked: officeInsertBlocked
    });
  } finally {
    await empConn.end();
  }

  // 2. Facility manager role: allowed reading analytics mart, denied DELETE on booking
  const facConn = await createIsolatedConnection(config.mysql.roles.facility);
  try {
    const [mart] = await facConn.query('SELECT COUNT(*) AS cnt FROM fact_utilization');
    let deleteBookingBlocked = false;
    try {
      await facConn.query('DELETE FROM booking WHERE booking_id = -1');
    } catch (err) {
      deleteBookingBlocked = err.code === 'ER_TABLEACCESS_DENIED_ERROR' || err.errno === 1142;
    }
    results.push({
      role: 'role_facility_mgr',
      user: config.mysql.roles.facility.user,
      allowedAnalyticsMartCount: mart[0].cnt,
      deleteBookingBlocked
    });
  } finally {
    await facConn.end();
  }

  // 3. Security staff role: allowed reading access_log & compliance view, denied updating room capacity
  const secConn = await createIsolatedConnection(config.mysql.roles.security);
  try {
    const [logs] = await secConn.query('SELECT COUNT(*) AS cnt FROM access_log');
    let roomUpdateBlocked = false;
    try {
      await secConn.query('UPDATE room SET capacity = 99 WHERE resource_id = -1');
    } catch (err) {
      roomUpdateBlocked = err.code === 'ER_TABLEACCESS_DENIED_ERROR' || err.errno === 1142;
    }
    results.push({
      role: 'role_security_staff',
      user: config.mysql.roles.security.user,
      allowedAccessLogCount: logs[0].cnt,
      modifyRoomCapacityBlocked: roomUpdateBlocked
    });
  } finally {
    await secConn.end();
  }

  // 4. Office admin role: allowed operational schema read/write, denied DROP DATABASE
  const admConn = await createIsolatedConnection(config.mysql.roles.admin);
  try {
    const [audit] = await admConn.query('SELECT COUNT(*) AS cnt FROM booking_audit_log');
    let dropDbBlocked = false;
    try {
      await admConn.query('DROP DATABASE nonexistent_privilege_check_db');
    } catch (err) {
      dropDbBlocked = err.code === 'ER_DBACCESS_DENIED_ERROR' || err.errno === 1044 || err.errno === 1227;
    }
    results.push({
      role: 'role_office_admin',
      user: config.mysql.roles.admin.user,
      allowedAuditLogCount: audit[0].cnt,
      globalDropDbBlocked: dropDbBlocked
    });
  } finally {
    await admConn.end();
  }

  return results;
}

module.exports = {
  safeEmployeeAndResourceLookup,
  verifyRbacMatrix
};

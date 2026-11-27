const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');
const { MongoClient } = require('mongodb');
const config = require('../src/config/env');
const { setupAndSeedMongo } = require('../nosql/01_mongo_setup_and_seed');

function splitSqlStatements(sqlText) {
  const lines = sqlText.replace(/\r\n/g, '\n').split('\n');
  let delimiter = ';';
  let buffer = '';
  const statements = [];

  for (const rawLine of lines) {
    const trimmed = rawLine.trim();
    if (!trimmed || trimmed.startsWith('--')) {
      continue;
    }

    const delimMatch = trimmed.match(/^DELIMITER\s+(\S+)$/i);
    if (delimMatch) {
      if (buffer.trim()) {
        statements.push(buffer.trim());
        buffer = '';
      }
      delimiter = delimMatch[1];
      continue;
    }

    buffer += rawLine + '\n';
    const trimmedRight = buffer.trimEnd();
    if (trimmedRight.endsWith(delimiter)) {
      const stmt = trimmedRight.slice(0, trimmedRight.length - delimiter.length).trim();
      if (stmt) statements.push(stmt);
      buffer = '';
    }
  }

  if (buffer.trim()) {
    statements.push(buffer.trim());
  }

  return statements;
}

async function runSqlFile(conn, filePath) {
  const fullPath = path.resolve(process.cwd(), filePath);
  const raw = fs.readFileSync(fullPath, 'utf8');
  const statements = splitSqlStatements(raw);
  for (const stmt of statements) {
    await conn.query(stmt);
  }
  console.log(`  [MySQL] Executed ${filePath} (${statements.length} statements)`);
}

function assertSafeIdentifier(val, label) {
  if (!/^[a-zA-Z0-9_]+$/.test(val)) {
    throw new Error(`Unsafe SQL identifier for ${label}: ${val}`);
  }
  return val;
}

async function provisionRbacUsers(conn) {
  const dbName = assertSafeIdentifier(config.mysql.database, 'MYSQL_DATABASE');

  const createUserAndGrantRole = async (username, password, roleName) => {
    const u = assertSafeIdentifier(username, 'user');
    const escapedPwd = conn.escape(password);
    for (const host of ['%', 'localhost']) {
      await conn.query(`CREATE USER IF NOT EXISTS '${u}'@'${host}' IDENTIFIED BY ${escapedPwd}`);
      await conn.query(`ALTER USER '${u}'@'${host}' IDENTIFIED BY ${escapedPwd}`);
      await conn.query(`GRANT '${roleName}' TO '${u}'@'${host}'`);
      await conn.query(`SET DEFAULT ROLE '${roleName}' TO '${u}'@'${host}'`);
    }
  };

  // Dedicated application service user (scoped to smart_workspace_db, never global SUPER)
  const appUser = assertSafeIdentifier(config.mysql.appUser, 'MYSQL_APP_USER');
  const appPwd = conn.escape(config.mysql.appPassword);
  for (const host of ['%', 'localhost']) {
    await conn.query(`CREATE USER IF NOT EXISTS '${appUser}'@'${host}' IDENTIFIED BY ${appPwd}`);
    await conn.query(`ALTER USER '${appUser}'@'${host}' IDENTIFIED BY ${appPwd}`);
    await conn.query(`GRANT 'role_office_admin' TO '${appUser}'@'${host}'`);
    await conn.query(`SET DEFAULT ROLE 'role_office_admin' TO '${appUser}'@'${host}'`);
    await conn.query(`GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON ${dbName}.* TO '${appUser}'@'${host}'`);
  }

  await createUserAndGrantRole(config.mysql.roles.employee.user, config.mysql.roles.employee.password, 'role_employee');
  await createUserAndGrantRole(config.mysql.roles.facility.user, config.mysql.roles.facility.password, 'role_facility_mgr');
  await createUserAndGrantRole(config.mysql.roles.security.user, config.mysql.roles.security.password, 'role_security_staff');
  await createUserAndGrantRole(config.mysql.roles.admin.user, config.mysql.roles.admin.password, 'role_office_admin');

  await conn.query('FLUSH PRIVILEGES');
  console.log('  [MySQL] Provisioned least-privilege app & 4 RBAC role accounts');
}

async function main() {
  console.log('=== Smart Workspace Allocation System: Idempotent Setup ===');

  if (!config.mysql.adminPassword) {
    console.warn('Warning: MYSQL_ADMIN_PASSWORD is empty in .env; attempting connection with empty password.');
  }

  const conn = await mysql.createConnection({
    host: config.mysql.host,
    port: config.mysql.port,
    user: config.mysql.adminUser,
    password: config.mysql.adminPassword,
    dateStrings: true
  });

  try {
    await runSqlFile(conn, 'sql/01_schema_ddl.sql');
    await runSqlFile(conn, 'sql/02_programmability.sql');
    await runSqlFile(conn, 'sql/03_seed_data.sql');
    await runSqlFile(conn, 'sql/07_rbac_security.sql');
    await provisionRbacUsers(conn);

    const [[counts]] = await conn.query(`
      SELECT
        (SELECT COUNT(*) FROM department) AS departments,
        (SELECT COUNT(*) FROM employee) AS employees,
        (SELECT COUNT(*) FROM office) AS offices,
        (SELECT COUNT(*) FROM floor) AS floors,
        (SELECT COUNT(*) FROM workspace_zone) AS zones,
        (SELECT COUNT(*) FROM workspace_resource) AS resources,
        (SELECT COUNT(*) FROM desk) AS desks,
        (SELECT COUNT(*) FROM room) AS rooms,
        (SELECT COUNT(*) FROM amenity) AS amenities,
        (SELECT COUNT(*) FROM resource_amenity) AS resourceAmenities,
        (SELECT COUNT(*) FROM booking) AS bookings,
        (SELECT COUNT(*) FROM cancellation) AS cancellations,
        (SELECT COUNT(*) FROM access_log) AS accessLogs,
        (SELECT COUNT(*) FROM booking_audit_log) AS auditLogs,
        (SELECT COUNT(*) FROM fact_utilization) AS martFactRows
    `);
    const totalOlptRecords = Object.entries(counts)
      .filter(([k]) => k !== 'martFactRows')
      .reduce((sum, [, v]) => sum + Number(v), 0);

    console.log('  [MySQL] Persisted row counts:', counts);
    console.log(`  [MySQL] Total OLTP records: ${totalOlptRecords} (Required: 200+)`);
  } finally {
    await conn.end();
  }

  const mongoClient = new MongoClient(config.mongo.uri, { serverSelectionTimeoutMS: 5000 });
  try {
    await mongoClient.connect();
    const db = mongoClient.db(config.mongo.database);
    await setupAndSeedMongo(db);
    const profiles = await db.collection('workspace_profiles').countDocuments();
    const catalog = await db.collection('amenity_catalog').countDocuments();
    const telemetry = await db.collection('sensor_telemetry').countDocuments();
    console.log(`  [MongoDB] Persisted docs -> workspace_profiles=${profiles}, amenity_catalog=${catalog}, sensor_telemetry=${telemetry}`);
  } finally {
    await mongoClient.close();
  }

  console.log('=== Setup completed successfully! ===');
}

main().catch((err) => {
  console.error('Setup failed:', err.message);
  process.exit(1);
});

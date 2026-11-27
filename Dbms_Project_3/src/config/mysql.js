const mysql = require('mysql2/promise');
const config = require('./env');

let appPool = null;

function getMysqlPool() {
  if (!appPool) {
    appPool = mysql.createPool({
      host: config.mysql.host,
      port: config.mysql.port,
      user: config.mysql.appUser,
      password: config.mysql.appPassword,
      database: config.mysql.database,
      waitForConnections: true,
      connectionLimit: 15,
      queueLimit: 0,
      timezone: 'Z',
      dateStrings: true
    });
  }
  return appPool;
}

async function createIsolatedConnection({ user, password, database = config.mysql.database } = {}) {
  return mysql.createConnection({
    host: config.mysql.host,
    port: config.mysql.port,
    user: user || config.mysql.appUser,
    password: password !== undefined ? password : config.mysql.appPassword,
    database,
    dateStrings: true
  });
}

async function checkMysqlHealth() {
  const pool = getMysqlPool();
  const [rows] = await pool.query('SELECT 1 AS ok, DATABASE() AS db, CURRENT_USER() AS currentUser');
  return rows[0];
}

async function closeMysqlPool() {
  if (appPool) {
    await appPool.end();
    appPool = null;
  }
}

module.exports = {
  getMysqlPool,
  createIsolatedConnection,
  checkMysqlHealth,
  closeMysqlPool
};

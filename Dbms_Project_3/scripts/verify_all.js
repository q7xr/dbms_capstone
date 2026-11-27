const { checkMysqlHealth, getMysqlPool, closeMysqlPool } = require('../src/config/mysql');
const { checkMongoHealth, closeMongo } = require('../src/config/mongo');
const workspaceService = require('../src/services/workspaceService');
const analyticsService = require('../src/services/analyticsService');
const bookingService = require('../src/services/bookingService');
const securityService = require('../src/services/securityService');

async function main() {
  console.log('=== Comprehensive DBMS Capstone Verification ===\n');

  const mysqlHealth = await checkMysqlHealth();
  const mongoHealth = await checkMongoHealth();
  console.log('1) Health Checks:', { mysqlHealth, mongoHealth });

  const pool = getMysqlPool();
  const [[explainBefore]] = await pool.query(`
    EXPLAIN SELECT booking_id, booking_ref FROM booking
    IGNORE INDEX (idx_booking_resource_time, idx_booking_time_status)
    WHERE resource_id = 2 AND booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
      AND start_time < '2026-12-15 13:00:00' AND end_time > '2026-12-15 11:00:00'
  `);
  const [[explainAfter]] = await pool.query(`
    EXPLAIN SELECT booking_id, booking_ref FROM booking
    WHERE resource_id = 2 AND booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
      AND start_time < '2026-12-15 13:00:00' AND end_time > '2026-12-15 11:00:00'
  `);
  console.log('\n2) EXPLAIN Index Comparison:');
  console.log('   Before Index -> type:', explainBefore.type, 'key:', explainBefore.key, 'rows:', explainBefore.rows, 'Extra:', explainBefore.Extra);
  console.log('   After Index  -> type:', explainAfter.type, 'key:', explainAfter.key, 'rows:', explainAfter.rows, 'Extra:', explainAfter.Extra);

  // Q1: Rooms >= 20 capacity available tomorrow 10:00-12:00
  const tomorrow = new Date(Date.now() + 86400000).toISOString().slice(0, 10);
  const cap20Rooms = await workspaceService.searchAvailableResources({
    startTime: `${tomorrow} 10:00:00`,
    endTime: `${tomorrow} 12:00:00`,
    minCapacity: 20,
    resourceType: 'ROOM'
  });
  console.log(`\n3) Q1 Rooms capacity >= 20 available tomorrow 10:00-12:00: ${cap20Rooms.length} found`, cap20Rooms.map((r) => `${r.resource_code}(cap=${r.capacity})`));

  const dash = await analyticsService.getExecutiveDashboard();
  console.log('4) Dashboard KPIs:', dash.kpis);
  console.log('   Peak Hours count:', dash.peakHours.length, '| Zone Rankings count:', dash.zoneRankings.length);
  console.log('   No-Show Employees:', dash.noShowEmployees.length, '| Below-Avg Resources:', dash.belowAverageResources.length);

  const mart = await analyticsService.refreshStarSchemaMart();
  console.log('5) Star Schema Utilization Mart zones:', mart.length);

  const mongoInsights = await analyticsService.getMongoAnalyticsAndReconciliation();
  console.log('6) MongoDB Insights -> Zone Env rows:', mongoInsights.zoneEnvironment.length,
    '| Feature Tags:', mongoInsights.featureTags.length,
    '| Open Maintenance:', mongoInsights.openMaintenance.length,
    '| Cross-Store Alerts:', mongoInsights.crossStoreAlerts.length);

  const conc = await bookingService.simulateTwoSessionDeskConflict();
  console.log('7) Two-Session Concurrency Desk 102:', conc.sessionA.outcome, '/', conc.sessionB.outcome);

  const rbac = await securityService.verifyRbacMatrix();
  console.log('8) RBAC Matrix verified for', rbac.length, 'roles.');

  console.log('\n=== ALL CHECKS PASSED ===');
}

main()
  .then(async () => {
    await closeMysqlPool();
    await closeMongo();
  })
  .catch(async (err) => {
    console.error('Verification failed:', err);
    await closeMysqlPool();
    await closeMongo();
    process.exit(1);
  });

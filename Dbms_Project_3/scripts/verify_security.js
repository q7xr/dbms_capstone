const securityService = require('../src/services/securityService');
const { closeMysqlPool } = require('../src/config/mysql');

async function main() {
  console.log('=== Phase 5/7: RBAC & SQL Injection Prevention Verification ===\n');

  const rbac = await securityService.verifyRbacMatrix();
  console.log('1) MySQL 8.0 RBAC Least-Privilege Matrix:');
  console.table(rbac);

  const payloads = ["' OR '1'='1", "'; DROP TABLE booking; --", 'Aarav'];
  console.log('\n2) SQL-Injection Parameterized Lookup Tests:');
  for (const payload of payloads) {
    const res = await securityService.safeEmployeeAndResourceLookup(payload);
    console.log(`   Payload=${JSON.stringify(payload)} -> mode=${res.queryMode}, employeesMatched=${res.employeesMatched}, resourcesMatched=${res.resourcesMatched}`);
  }
}

main()
  .then(() => closeMysqlPool())
  .catch(async (err) => {
    console.error('Security verification failed:', err);
    await closeMysqlPool();
    process.exit(1);
  });

const { createIsolatedConnection, closeMysqlPool } = require('../src/config/mysql');
const bookingService = require('../src/services/bookingService');

async function demonstrateDeadlockAndPrevention() {
  const s1 = await createIsolatedConnection();
  const s2 = await createIsolatedConnection();

  let deadlockObserved = false;
  let victimError = null;

  try {
    await s1.query('SET SESSION innodb_lock_wait_timeout = 5');
    await s2.query('SET SESSION innodb_lock_wait_timeout = 5');

    await s1.beginTransaction();
    await s2.beginTransaction();

    // Opposite lock acquisition order triggers a classic InnoDB wait-for cycle deadlock
    await s1.query('SELECT resource_id FROM workspace_resource WHERE resource_id = 1 FOR UPDATE');
    await s2.query('SELECT resource_id FROM workspace_resource WHERE resource_id = 2 FOR UPDATE');

    const p1 = s1.query('SELECT resource_id FROM workspace_resource WHERE resource_id = 2 FOR UPDATE').catch((e) => e);
    const p2 = s2.query('SELECT resource_id FROM workspace_resource WHERE resource_id = 1 FOR UPDATE').catch((e) => e);

    const [r1, r2] = await Promise.all([p1, p2]);
    for (const res of [r1, r2]) {
      if (res instanceof Error && (res.code === 'ER_LOCK_DEADLOCK' || res.errno === 1213)) {
        deadlockObserved = true;
        victimError = `${res.code} (errno ${res.errno}): ${res.message}`;
      }
    }

    await s1.rollback().catch(() => {});
    await s2.rollback().catch(() => {});
  } finally {
    await s1.end();
    await s2.end();
  }

  return {
    deadlockObserved,
    victimError,
    preventionRule: 'Canonical resource_id ascending lock ordering + bounded retry on ER_LOCK_DEADLOCK (1213).'
  };
}

async function main() {
  console.log('=== Section 8: Two-Session Concurrency & Deadlock Verification ===\n');

  const conflictProof = await bookingService.simulateTwoSessionDeskConflict({
    resourceCode: 'DESK-102',
    dateStr: '2026-12-15',
    empAId: 1,
    empBId: 2,
    cleanupAfter: true
  });

  console.log('1) Desk 102 Two-Session Conflict Test (A: 10:00-12:00 vs B: 11:00-13:00):');
  console.table(conflictProof.timeline);
  console.log('   Session A:', conflictProof.sessionA);
  console.log('   Session B:', conflictProof.sessionB);

  const deadlockProof = await demonstrateDeadlockAndPrevention();
  console.log('\n2) Opposite-Order Resource Lock Deadlock Test:');
  console.log(deadlockProof);

  if (conflictProof.sessionA.outcome !== 'COMMITTED' || conflictProof.sessionB.outcome !== 'PREVENTED_ROLLBACK') {
    throw new Error('Two-session conflict prevention check failed.');
  }
  if (!deadlockProof.deadlockObserved) {
    throw new Error('Deadlock demonstration did not trigger ER_LOCK_DEADLOCK as expected.');
  }
}

main()
  .then(() => closeMysqlPool())
  .catch(async (err) => {
    console.error('Concurrency verification failed:', err);
    await closeMysqlPool();
    process.exit(1);
  });

const express = require('express');
const { checkMysqlHealth } = require('../config/mysql');
const { checkMongoHealth } = require('../config/mongo');

const router = express.Router();

router.get('/', async (_req, res) => {
  const result = { status: 'ok', timestamp: new Date().toISOString(), mysql: null, mongo: null };
  try {
    result.mysql = await checkMysqlHealth();
  } catch (err) {
    result.status = 'degraded';
    result.mysql = { ok: false, error: err.message };
  }
  try {
    result.mongo = await checkMongoHealth();
  } catch (err) {
    result.status = 'degraded';
    result.mongo = { ok: false, error: err.message };
  }
  res.status(result.status === 'ok' ? 200 : 503).json(result);
});

module.exports = router;

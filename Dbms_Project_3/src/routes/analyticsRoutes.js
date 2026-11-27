const express = require('express');
const analyticsService = require('../services/analyticsService');

const router = express.Router();

router.get('/dashboard', async (_req, res, next) => {
  try {
    res.json(await analyticsService.getExecutiveDashboard());
  } catch (err) {
    next(err);
  }
});

router.get('/mongo-insights', async (_req, res, next) => {
  try {
    res.json(await analyticsService.getMongoAnalyticsAndReconciliation());
  } catch (err) {
    next(err);
  }
});

router.post('/mart/refresh', async (_req, res, next) => {
  try {
    res.json(await analyticsService.refreshStarSchemaMart());
  } catch (err) {
    next(err);
  }
});

module.exports = router;

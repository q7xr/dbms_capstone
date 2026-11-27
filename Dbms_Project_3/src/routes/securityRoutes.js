const express = require('express');
const securityService = require('../services/securityService');

const router = express.Router();

router.get('/safe-search', async (req, res, next) => {
  try {
    const q = req.query.q || '';
    res.json(await securityService.safeEmployeeAndResourceLookup(q));
  } catch (err) {
    next(err);
  }
});

router.get('/rbac-verify', async (_req, res, next) => {
  try {
    res.json(await securityService.verifyRbacMatrix());
  } catch (err) {
    next(err);
  }
});

module.exports = router;

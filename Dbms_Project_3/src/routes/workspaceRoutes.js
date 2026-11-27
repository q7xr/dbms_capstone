const express = require('express');
const workspaceService = require('../services/workspaceService');

const router = express.Router();

router.get('/hierarchy', async (_req, res, next) => {
  try {
    res.json(await workspaceService.getOfficesAndZones());
  } catch (err) {
    next(err);
  }
});

router.get('/employees', async (_req, res, next) => {
  try {
    res.json(await workspaceService.getEmployees());
  } catch (err) {
    next(err);
  }
});

router.get('/availability/current', async (req, res, next) => {
  try {
    const { officeCode, resourceType } = req.query;
    res.json(await workspaceService.getCurrentAvailability({ officeCode, resourceType }));
  } catch (err) {
    next(err);
  }
});

router.get('/availability/search', async (req, res, next) => {
  try {
    const { startTime, endTime, minCapacity, resourceType, officeCode } = req.query;
    if (!startTime || !endTime) {
      return res.status(400).json({ error: 'startTime and endTime query parameters are required.' });
    }
    const data = await workspaceService.searchAvailableResources({
      startTime,
      endTime,
      minCapacity: minCapacity || 1,
      resourceType: resourceType || null,
      officeCode: officeCode || null
    });
    res.json(data);
  } catch (err) {
    next(err);
  }
});

router.get('/profiles/:resourceCode', async (req, res, next) => {
  try {
    const doc = await workspaceService.getMongoProfile(req.params.resourceCode);
    if (!doc) return res.status(404).json({ error: 'Workspace MongoDB profile not found.' });
    res.json(doc);
  } catch (err) {
    next(err);
  }
});

router.patch('/profiles/:resourceCode', async (req, res, next) => {
  try {
    const updated = await workspaceService.upsertMongoProfileNote(req.params.resourceCode, req.body || {});
    if (!updated) return res.status(404).json({ error: 'Workspace MongoDB profile not found.' });
    res.json(updated);
  } catch (err) {
    next(err);
  }
});

module.exports = router;

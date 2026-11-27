const express = require('express');
const bookingService = require('../services/bookingService');

const router = express.Router();

router.get('/', async (req, res, next) => {
  try {
    const { status, limit } = req.query;
    res.json(await bookingService.listBookings({ status: status || null, limit: limit || 50 }));
  } catch (err) {
    next(err);
  }
});

router.post('/', async (req, res, next) => {
  try {
    const { empId, resourceId, startTime, endTime, purpose, attendeeCount } = req.body || {};
    if (!empId || !resourceId || !startTime || !endTime || !purpose) {
      return res.status(400).json({ error: 'empId, resourceId, startTime, endTime, and purpose are required.' });
    }
    const created = await bookingService.createBooking({
      empId,
      resourceId,
      startTime,
      endTime,
      purpose,
      attendeeCount: attendeeCount || 1
    });
    res.status(201).json(created);
  } catch (err) {
    if (err.sqlState === '45000') {
      return res.status(409).json({ error: err.message, sqlState: err.sqlState });
    }
    next(err);
  }
});

router.post('/:bookingId/cancel', async (req, res, next) => {
  try {
    const { cancelledByEmpId, reason } = req.body || {};
    if (!cancelledByEmpId) {
      return res.status(400).json({ error: 'cancelledByEmpId is required.' });
    }
    const out = await bookingService.cancelBooking({
      bookingId: req.params.bookingId,
      cancelledByEmpId,
      reason
    });
    res.json(out);
  } catch (err) {
    if (err.sqlState === '45000') {
      return res.status(409).json({ error: err.message, sqlState: err.sqlState });
    }
    next(err);
  }
});

router.post('/:bookingId/checkin', async (req, res, next) => {
  try {
    const { accessMethod, verifiedByEmpId } = req.body || {};
    const out = await bookingService.checkInBooking({
      bookingId: req.params.bookingId,
      accessMethod,
      verifiedByEmpId
    });
    res.json(out);
  } catch (err) {
    if (err.message.includes('Cannot check in') || err.message.includes('not found')) {
      return res.status(409).json({ error: err.message });
    }
    next(err);
  }
});

router.post('/:bookingId/checkout', async (req, res, next) => {
  try {
    const out = await bookingService.checkOutBooking({ bookingId: req.params.bookingId });
    res.json(out);
  } catch (err) {
    if (err.message.includes('No active check-in')) {
      return res.status(409).json({ error: err.message });
    }
    next(err);
  }
});

router.post('/noshow-sweep', async (req, res, next) => {
  try {
    const { cutoffTime } = req.body || {};
    res.json(await bookingService.runNoShowSweep(cutoffTime || null));
  } catch (err) {
    next(err);
  }
});

router.post('/concurrency-demo', async (req, res, next) => {
  try {
    const { resourceCode, dateStr } = req.body || {};
    const result = await bookingService.simulateTwoSessionDeskConflict({
      resourceCode: resourceCode || 'DESK-102',
      dateStr: dateStr || '2026-12-15',
      cleanupAfter: true
    });
    res.json(result);
  } catch (err) {
    next(err);
  }
});

module.exports = router;

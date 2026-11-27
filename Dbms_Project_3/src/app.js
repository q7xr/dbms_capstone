const path = require('path');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');

const healthRoutes = require('./routes/healthRoutes');
const workspaceRoutes = require('./routes/workspaceRoutes');
const bookingRoutes = require('./routes/bookingRoutes');
const analyticsRoutes = require('./routes/analyticsRoutes');
const securityRoutes = require('./routes/securityRoutes');

function createApp() {
  const app = express();

  app.use(helmet({ contentSecurityPolicy: false }));
  app.use(cors());
  app.use(express.json());
  app.use(express.static(path.resolve(process.cwd(), 'public')));

  app.use('/api/health', healthRoutes);
  app.use('/api/workspaces', workspaceRoutes);
  app.use('/api/bookings', bookingRoutes);
  app.use('/api/analytics', analyticsRoutes);
  app.use('/api/security', securityRoutes);

  app.use((err, _req, res, _next) => {
    const status = err.statusCode || 500;
    res.status(status).json({
      error: err.message || 'Internal Server Error'
    });
  });

  return app;
}

module.exports = { createApp };

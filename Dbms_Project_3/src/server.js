const config = require('./config/env');
const { createApp } = require('./app');
const { closeMysqlPool } = require('./config/mysql');
const { closeMongo } = require('./config/mongo');

const app = createApp();

const server = app.listen(config.port, config.host, () => {
  console.log(`Smart Workspace Allocation Server listening on http://localhost:${config.port}`);
});

async function shutdown(signal) {
  console.log(`Received ${signal}, shutting down cleanly...`);
  server.close(async () => {
    await Promise.allSettled([closeMysqlPool(), closeMongo()]);
    process.exit(0);
  });
}

process.on('SIGINT', () => shutdown('SIGINT'));
process.on('SIGTERM', () => shutdown('SIGTERM'));

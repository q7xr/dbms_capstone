const { MongoClient } = require('mongodb');
const config = require('./env');

let client = null;
let dbInstance = null;

async function getMongoDb() {
  if (!dbInstance) {
    client = new MongoClient(config.mongo.uri, {
      serverSelectionTimeoutMS: 5000
    });
    await client.connect();
    dbInstance = client.db(config.mongo.database);
  }
  return dbInstance;
}

async function checkMongoHealth() {
  const db = await getMongoDb();
  const ping = await db.command({ ping: 1 });
  const collections = (await db.listCollections().toArray()).map((c) => c.name);
  return { ok: ping.ok === 1, db: db.databaseName, collections };
}

async function closeMongo() {
  if (client) {
    await client.close();
    client = null;
    dbInstance = null;
  }
}

module.exports = {
  getMongoDb,
  checkMongoHealth,
  closeMongo
};

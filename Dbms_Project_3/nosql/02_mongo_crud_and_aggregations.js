// ============================================================================
// Project 3: Smart Office Seat & Co-working Space Allocation System
// File: nosql/02_mongo_crud_and_aggregations.js
// Purpose: Reusable MongoDB CRUD operations & 4 CO4 Aggregation Pipelines
// ============================================================================

/**
 * Aggregation 1: Zone Environmental Comfort & Sensor Occupancy Summary
 * Computes average CO2, temperature, noise dB, and PIR-detected occupancy %
 */
async function getZoneEnvironmentalSummary(db) {
  return db.collection('sensor_telemetry').aggregate([
    {
      $group: {
        _id: { officeCode: '$officeCode', zoneCode: '$zoneCode' },
        readingsCount: { $sum: 1 },
        avgCo2Ppm: { $avg: '$co2Ppm' },
        avgTempCelsius: { $avg: '$tempCelsius' },
        avgNoiseDb: { $avg: '$noiseDb' },
        occupiedReadings: { $sum: { $cond: ['$detectedOccupied', 1, 0] } }
      }
    },
    {
      $project: {
        _id: 0,
        officeCode: '$_id.officeCode',
        zoneCode: '$_id.zoneCode',
        readingsCount: 1,
        avgCo2Ppm: { $round: ['$avgCo2Ppm', 1] },
        avgTempCelsius: { $round: ['$avgTempCelsius', 1] },
        avgNoiseDb: { $round: ['$avgNoiseDb', 1] },
        sensorOccupancyPct: {
          $round: [{ $multiply: [{ $divide: ['$occupiedReadings', '$readingsCount'] }, 100] }, 1]
        }
      }
    },
    { $sort: { sensorOccupancyPct: -1, zoneCode: 1 } }
  ]).toArray();
}

/**
 * Aggregation 2: Ergonomic & Feature Tag Distribution Across Offices ($unwind)
 */
async function getFeatureTagBreakdown(db) {
  return db.collection('workspace_profiles').aggregate([
    { $unwind: '$ergonomicTags' },
    {
      $group: {
        _id: { officeCode: '$officeCode', tag: '$ergonomicTags' },
        resourceCount: { $sum: 1 },
        resources: { $push: '$resourceCode' }
      }
    },
    {
      $project: {
        _id: 0,
        officeCode: '$_id.officeCode',
        tag: '$_id.tag',
        resourceCount: 1,
        sampleResources: { $slice: ['$resources', 5] }
      }
    },
    { $sort: { officeCode: 1, resourceCount: -1 } }
  ]).toArray();
}

/**
 * Aggregation 3: Open Maintenance Tickets Embedded in Workspace Profiles
 */
async function getOpenMaintenanceIssues(db) {
  return db.collection('workspace_profiles').aggregate([
    { $unwind: '$maintenanceHistory' },
    { $match: { 'maintenanceHistory.status': 'OPEN' } },
    {
      $project: {
        _id: 0,
        resourceCode: 1,
        resourceType: 1,
        officeCode: 1,
        zoneCode: 1,
        issue: '$maintenanceHistory.issue',
        date: '$maintenanceHistory.date',
        technician: '$maintenanceHistory.technician'
      }
    }
  ]).toArray();
}

/**
 * Aggregation 4: Latest Sensor Snapshot per Resource ($sort + $first)
 * Used by application layer for MySQL <-> MongoDB "Ghost Booking" reconciliation.
 */
async function getLatestSensorStateByResource(db) {
  return db.collection('sensor_telemetry').aggregate([
    { $sort: { recordedAt: -1 } },
    {
      $group: {
        _id: '$resourceCode',
        latestDetectedOccupied: { $first: '$detectedOccupied' },
        latestCo2Ppm: { $first: '$co2Ppm' },
        latestTempCelsius: { $first: '$tempCelsius' },
        latestNoiseDb: { $first: '$noiseDb' },
        lastSeenAt: { $first: '$recordedAt' }
      }
    },
    {
      $project: {
        _id: 0,
        resourceCode: '$_id',
        latestDetectedOccupied: 1,
        latestCo2Ppm: 1,
        latestTempCelsius: 1,
        latestNoiseDb: 1,
        lastSeenAt: 1
      }
    }
  ]).toArray();
}

module.exports = {
  getZoneEnvironmentalSummary,
  getFeatureTagBreakdown,
  getOpenMaintenanceIssues,
  getLatestSensorStateByResource
};

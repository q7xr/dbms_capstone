const { getMysqlPool, createIsolatedConnection } = require('../config/mysql');
const { getMongoDb } = require('../config/mongo');
const {
  getZoneEnvironmentalSummary,
  getFeatureTagBreakdown,
  getOpenMaintenanceIssues,
  getLatestSensorStateByResource
} = require('../../nosql/02_mongo_crud_and_aggregations');

async function getExecutiveDashboard() {
  const pool = getMysqlPool();

  const [[kpis]] = await pool.query(`
    SELECT
      (SELECT COUNT(*) FROM workspace_resource WHERE status = 'ACTIVE') AS activeResources,
      (SELECT COUNT(*) FROM workspace_resource WHERE resource_type = 'DESK' AND status = 'ACTIVE') AS activeDesks,
      (SELECT COUNT(*) FROM workspace_resource WHERE resource_type = 'ROOM' AND status = 'ACTIVE') AS activeRooms,
      (SELECT COUNT(*) FROM employee WHERE is_active = 1) AS activeEmployees,
      (SELECT COUNT(*) FROM booking) AS totalBookings,
      (SELECT COUNT(*) FROM booking WHERE booking_status = 'CONFIRMED') AS confirmedBookings,
      (SELECT COUNT(*) FROM booking WHERE booking_status = 'CHECKED_IN') AS checkedInNow,
      (SELECT COUNT(*) FROM booking WHERE booking_status = 'NO_SHOW') AS noShowBookings,
      (SELECT COUNT(*) FROM booking WHERE booking_status = 'CANCELLED') AS cancelledBookings
  `);

  const [peakHours] = await pool.query(`
    WITH hourly_demand AS (
      SELECT
        HOUR(start_time) AS bookingHour,
        COUNT(*) AS totalBookings,
        SUM(TIMESTAMPDIFF(MINUTE, start_time, end_time)) AS totalBookedMinutes
      FROM booking
      WHERE booking_status IN ('CONFIRMED', 'CHECKED_IN', 'COMPLETED')
      GROUP BY HOUR(start_time)
    )
    SELECT
      LPAD(bookingHour, 2, '0') AS hourLabel,
      bookingHour,
      totalBookings,
      totalBookedMinutes,
      ROUND((totalBookings * 100.0) / NULLIF(SUM(totalBookings) OVER (), 0), 2) AS sharePct,
      RANK() OVER (ORDER BY totalBookings DESC, totalBookedMinutes DESC) AS demandRank
    FROM hourly_demand
    ORDER BY bookingHour
  `);

  const [zoneRankings] = await pool.query(`
    WITH zone_metrics AS (
      SELECT
        o.office_code AS officeCode,
        wz.zone_code AS zoneCode,
        wz.zone_name AS zoneName,
        wz.zone_category AS zoneCategory,
        COUNT(DISTINCT wr.resource_id) AS resourceCount,
        COUNT(b.booking_id) AS occupyingBookings,
        COALESCE(SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)), 0) AS bookedMinutes,
        COALESCE(SUM(TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time))), 0) AS occupiedMinutes
      FROM workspace_zone wz
      JOIN floor f ON f.floor_id = wz.floor_id
      JOIN office o ON o.office_id = f.office_id
      LEFT JOIN workspace_resource wr ON wr.zone_id = wz.zone_id AND wr.status = 'ACTIVE'
      LEFT JOIN booking b ON b.resource_id = wr.resource_id
                         AND b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
      LEFT JOIN access_log al ON al.booking_id = b.booking_id
      GROUP BY o.office_code, wz.zone_code, wz.zone_name, wz.zone_category
    )
    SELECT
      officeCode, zoneCode, zoneName, zoneCategory, resourceCount, occupyingBookings,
      ROUND(bookedMinutes / 60.0, 2) AS bookedHours,
      ROUND(occupiedMinutes / 60.0, 2) AS occupiedHours,
      DENSE_RANK() OVER (ORDER BY bookedMinutes DESC) AS utilizationRank
    FROM zone_metrics
    ORDER BY utilizationRank, zoneCode
  `);

  const [noShowEmployees] = await pool.query(`
    SELECT
      e.emp_id AS empId,
      e.emp_code AS empCode,
      e.full_name AS fullName,
      d.dept_name AS deptName,
      COUNT(b.booking_id) AS uncheckedReservations,
      SUM(CASE WHEN b.booking_status = 'NO_SHOW' THEN 1 ELSE 0 END) AS noShowCount,
      MAX(b.start_time) AS latestReservationTime
    FROM employee e
    JOIN department d ON d.dept_id = e.dept_id
    JOIN booking b ON b.emp_id = e.emp_id
    LEFT JOIN access_log al ON al.booking_id = b.booking_id
    WHERE b.booking_status IN ('NO_SHOW', 'CONFIRMED')
      AND al.access_id IS NULL
      AND b.start_time <= NOW()
    GROUP BY e.emp_id, e.emp_code, e.full_name, d.dept_name
    ORDER BY uncheckedReservations DESC, e.emp_code
  `);

  const [belowAverageResources] = await pool.query(`
    WITH resource_usage AS (
      SELECT
        wr.resource_id AS resourceId,
        wr.resource_code AS resourceCode,
        wr.resource_name AS resourceName,
        wr.resource_type AS resourceType,
        wz.zone_code AS zoneCode,
        COALESCE(SUM(
          CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
               THEN TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time) ELSE 0 END
        ), 0) AS bookedMinutes
      FROM workspace_resource wr
      JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
      LEFT JOIN booking b ON b.resource_id = wr.resource_id
      WHERE wr.status = 'ACTIVE'
      GROUP BY wr.resource_id, wr.resource_code, wr.resource_name, wr.resource_type, wz.zone_code
    )
    SELECT
      resourceId, resourceCode, resourceName, resourceType, zoneCode,
      ROUND(bookedMinutes / 60.0, 2) AS bookedHours,
      ROUND((SELECT AVG(bookedMinutes) FROM resource_usage) / 60.0, 2) AS fleetAvgHours
    FROM resource_usage
    WHERE bookedMinutes < (SELECT AVG(bookedMinutes) FROM resource_usage)
    ORDER BY bookedMinutes ASC, resourceCode
  `);

  const [dailyOccupancy] = await pool.query(`
    WITH daily_occ AS (
      SELECT
        DATE(b.start_time) AS bookingDate,
        YEARWEEK(b.start_time, 3) AS isoYearWeek,
        COUNT(b.booking_id) AS bookingsCount,
        ROUND(SUM(TIMESTAMPDIFF(MINUTE, b.start_time, b.end_time)) / 60.0, 2) AS bookedHours,
        ROUND(COALESCE(SUM(TIMESTAMPDIFF(MINUTE, al.check_in_time, COALESCE(al.check_out_time, b.end_time))), 0) / 60.0, 2) AS actualHours
      FROM booking b
      LEFT JOIN access_log al ON al.booking_id = b.booking_id
      WHERE b.booking_status IN ('CONFIRMED','CHECKED_IN','COMPLETED')
      GROUP BY DATE(b.start_time), YEARWEEK(b.start_time, 3)
    )
    SELECT
      bookingDate, isoYearWeek, bookingsCount, bookedHours, actualHours,
      ROUND(AVG(bookedHours) OVER (ORDER BY bookingDate ROWS BETWEEN 6 PRECEDING AND CURRENT ROW), 2) AS rolling7dAvgHours
    FROM daily_occ
    ORDER BY bookingDate DESC
    LIMIT 14
  `);

  return {
    kpis,
    peakHours,
    zoneRankings,
    noShowEmployees,
    belowAverageResources,
    dailyOccupancy
  };
}

async function getMongoAnalyticsAndReconciliation() {
  const db = await getMongoDb();
  const pool = getMysqlPool();

  const [zoneEnv, featureTags, openMaintenance, latestSensors] = await Promise.all([
    getZoneEnvironmentalSummary(db),
    getFeatureTagBreakdown(db),
    getOpenMaintenanceIssues(db),
    getLatestSensorStateByResource(db)
  ]);

  // Cross-store polyglot reconciliation: MySQL active/checked-in bookings vs MongoDB sensor state
  const [mysqlLive] = await pool.query(`
    SELECT
      wr.resource_code AS resourceCode,
      wr.resource_name AS resourceName,
      wr.resource_type AS resourceType,
      COUNT(CASE WHEN b.booking_status = 'NO_SHOW' THEN 1 END) AS historicalNoShows,
      MAX(CASE WHEN b.booking_status IN ('CONFIRMED','CHECKED_IN') AND b.start_time <= NOW() AND b.end_time > NOW()
               THEN b.booking_status ELSE NULL END) AS currentMysqlBookingStatus
    FROM workspace_resource wr
    LEFT JOIN booking b ON b.resource_id = wr.resource_id
    WHERE wr.status = 'ACTIVE'
    GROUP BY wr.resource_code, wr.resource_name, wr.resource_type
  `);

  const sensorMap = new Map(latestSensors.map((s) => [s.resourceCode, s]));
  const crossStoreAlerts = [];
  for (const row of mysqlLive) {
    const sensor = sensorMap.get(row.resourceCode);
    if (!sensor) continue;
    let flag = 'ALIGNED';
    if (row.currentMysqlBookingStatus && !sensor.latestDetectedOccupied) {
      flag = 'POTENTIAL_GHOST_BOOKING';
    } else if (!row.currentMysqlBookingStatus && sensor.latestDetectedOccupied) {
      flag = 'UNBOOKED_WALKIN_OCCUPANCY';
    }
    if (flag !== 'ALIGNED' || row.historicalNoShows > 0) {
      crossStoreAlerts.push({
        resourceCode: row.resourceCode,
        resourceName: row.resourceName,
        resourceType: row.resourceType,
        mysqlStatus: row.currentMysqlBookingStatus || 'IDLE',
        historicalNoShows: Number(row.historicalNoShows),
        sensorOccupied: sensor.latestDetectedOccupied,
        co2Ppm: sensor.latestCo2Ppm,
        noiseDb: sensor.latestNoiseDb,
        reconciliationFlag: flag
      });
    }
  }

  return {
    zoneEnvironment: zoneEnv,
    featureTags,
    openMaintenance,
    crossStoreAlerts: crossStoreAlerts.slice(0, 20)
  };
}

async function refreshStarSchemaMart() {
  const conn = await createIsolatedConnection();
  try {
    await conn.query(
      'CALL sp_refresh_utilization_mart(DATE_SUB(CURDATE(), INTERVAL 30 DAY), DATE_ADD(CURDATE(), INTERVAL 14 DAY))'
    );
    const [martSummary] = await conn.query(`
      SELECT
        dr.office_code AS officeCode,
        dr.zone_code AS zoneCode,
        COUNT(*) AS factRows,
        SUM(f.total_bookings) AS totalBookings,
        SUM(f.booked_minutes) AS bookedMinutes,
        SUM(f.actual_occupied_minutes) AS actualOccupiedMinutes,
        ROUND(AVG(f.utilization_pct), 2) AS avgUtilizationPct
      FROM fact_utilization f
      JOIN dim_resource dr ON dr.resource_key = f.resource_key
      GROUP BY dr.office_code, dr.zone_code
      ORDER BY avgUtilizationPct DESC
    `);
    return martSummary;
  } finally {
    await conn.end();
  }
}

module.exports = {
  getExecutiveDashboard,
  getMongoAnalyticsAndReconciliation,
  refreshStarSchemaMart
};

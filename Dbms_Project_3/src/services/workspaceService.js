const { getMysqlPool } = require('../config/mysql');
const { getMongoDb } = require('../config/mongo');

async function getOfficesAndZones() {
  const pool = getMysqlPool();
  const [rows] = await pool.query(`
    SELECT
      o.office_id, o.office_code, o.office_name, o.city,
      f.floor_id, f.floor_number, f.floor_name,
      wz.zone_id, wz.zone_code, wz.zone_name, wz.zone_category, wz.max_occupancy
    FROM office o
    JOIN floor f ON f.office_id = o.office_id
    JOIN workspace_zone wz ON wz.floor_id = f.floor_id
    ORDER BY o.office_code, f.floor_number, wz.zone_code
  `);
  return rows;
}

async function getEmployees() {
  const pool = getMysqlPool();
  const [rows] = await pool.query(`
    SELECT
      e.emp_id, e.emp_code, e.full_name, e.email, e.emp_role,
      e.badge_number, e.is_active,
      d.dept_code, d.dept_name,
      m.full_name AS manager_name
    FROM employee e
    JOIN department d ON d.dept_id = e.dept_id
    LEFT JOIN employee m ON m.emp_id = e.manager_id
    ORDER BY e.emp_id
  `);
  return rows;
}

async function getCurrentAvailability({ officeCode, resourceType } = {}) {
  const pool = getMysqlPool();
  const conditions = [];
  const params = [];

  if (officeCode) {
    conditions.push('office_code = ?');
    params.push(officeCode);
  }
  if (resourceType) {
    conditions.push('resource_type = ?');
    params.push(resourceType);
  }

  const whereClause = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';
  const [rows] = await pool.query(
    `SELECT * FROM vw_current_resource_availability ${whereClause} ORDER BY office_code, floor_number, resource_code`,
    params
  );

  // Enrich with MongoDB flexible hardware & ergonomic metadata (Polyglot Persistence)
  const db = await getMongoDb();
  const profiles = await db.collection('workspace_profiles').find({}, {
    projection: { _id: 0, resourceCode: 1, layoutCoords: 1, hardwareSpecs: 1, ergonomicTags: 1, maintenanceHistory: 1 }
  }).toArray();
  const profileMap = new Map(profiles.map((p) => [p.resourceCode, p]));

  return rows.map((r) => ({
    ...r,
    mongoProfile: profileMap.get(r.resource_code) || null
  }));
}

async function searchAvailableResources({ startTime, endTime, minCapacity = 1, resourceType = null, officeCode = null }) {
  const pool = getMysqlPool();
  const params = [startTime, endTime, Number(minCapacity)];
  let extraFilters = '';

  if (resourceType) {
    extraFilters += ' AND wr.resource_type = ?';
    params.push(resourceType);
  }
  if (officeCode) {
    extraFilters += ' AND o.office_code = ?';
    params.push(officeCode);
  }

  const [rows] = await pool.query(
    `SELECT
      wr.resource_id,
      wr.resource_code,
      wr.resource_name,
      wr.resource_type,
      o.office_code,
      o.office_name,
      f.floor_number,
      wz.zone_code,
      wz.zone_name,
      COALESCE(r.capacity, 1) AS capacity,
      r.room_category,
      d.desk_type,
      COALESCE(GROUP_CONCAT(a.amenity_name ORDER BY a.amenity_name SEPARATOR ', '), 'Standard') AS amenities
    FROM workspace_resource wr
    JOIN workspace_zone wz ON wz.zone_id = wr.zone_id
    JOIN floor f           ON f.floor_id = wz.floor_id
    JOIN office o          ON o.office_id = f.office_id
    LEFT JOIN room r       ON r.resource_id = wr.resource_id
    LEFT JOIN desk d       ON d.resource_id = wr.resource_id
    LEFT JOIN resource_amenity ra ON ra.resource_id = wr.resource_id
    LEFT JOIN amenity a           ON a.amenity_id = ra.amenity_id
    WHERE wr.status = 'ACTIVE'
      AND wr.is_bookable = 1
      AND fn_is_resource_available(wr.resource_id, ?, ?) = 1
      AND COALESCE(r.capacity, 1) >= ?
      ${extraFilters}
    GROUP BY wr.resource_id, wr.resource_code, wr.resource_name, wr.resource_type,
             o.office_code, o.office_name, f.floor_number, wz.zone_code, wz.zone_name,
             COALESCE(r.capacity, 1), r.room_category, d.desk_type
    ORDER BY capacity DESC, wr.resource_code`,
    params
  );

  return rows;
}

async function getMongoProfile(resourceCode) {
  const db = await getMongoDb();
  return db.collection('workspace_profiles').findOne({ resourceCode }, { projection: { _id: 0 } });
}

async function upsertMongoProfileNote(resourceCode, { ergonomicTags, hardwareSpecs, maintenanceEntry }) {
  const db = await getMongoDb();
  const updateOps = { $set: { updatedAt: new Date() } };

  if (Array.isArray(ergonomicTags)) {
    updateOps.$set.ergonomicTags = ergonomicTags;
  }
  if (hardwareSpecs && typeof hardwareSpecs === 'object') {
    for (const [k, v] of Object.entries(hardwareSpecs)) {
      updateOps.$set[`hardwareSpecs.${k}`] = v;
    }
  }
  if (maintenanceEntry && maintenanceEntry.issue) {
    updateOps.$push = {
      maintenanceHistory: {
        date: new Date().toISOString().slice(0, 10),
        issue: String(maintenanceEntry.issue),
        status: maintenanceEntry.status || 'OPEN',
        technician: maintenanceEntry.technician || 'Facility Ops'
      }
    };
  }

  const res = await db.collection('workspace_profiles').findOneAndUpdate(
    { resourceCode },
    updateOps,
    { returnDocument: 'after', projection: { _id: 0 } }
  );
  return res;
}

module.exports = {
  getOfficesAndZones,
  getEmployees,
  getCurrentAvailability,
  searchAvailableResources,
  getMongoProfile,
  upsertMongoProfileNote
};

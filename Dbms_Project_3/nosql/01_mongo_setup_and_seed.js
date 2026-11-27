// ============================================================================
// Project 3: Smart Office Seat & Co-working Space Allocation System
// File: nosql/01_mongo_setup_and_seed.js
// Purpose: CO4 MongoDB Document Store Setup (Collections, Schema Validation,
//          Indexes, and Rich Polymorphic Workspace/Amenity/Telemetry Documents)
// Usage:   Can be imported by scripts/setup_all.js OR run via mongosh
// ============================================================================

async function setupAndSeedMongo(db) {
  // 1. workspace_profiles (Polymorphic layout, hardware specs, ergonomic tags, maintenance history)
  const existingCollections = (await db.listCollections().toArray()).map((c) => c.name);

  if (!existingCollections.includes('workspace_profiles')) {
    await db.createCollection('workspace_profiles', {
      validator: {
        $jsonSchema: {
          bsonType: 'object',
          required: ['resourceCode', 'resourceType', 'officeCode', 'layoutCoords', 'hardwareSpecs'],
          properties: {
            resourceCode: { bsonType: 'string' },
            resourceType: { enum: ['DESK', 'ROOM'] },
            officeCode: { bsonType: 'string' },
            zoneCode: { bsonType: 'string' },
            layoutCoords: {
              bsonType: 'object',
              required: ['floorNumber', 'x', 'y'],
              properties: {
                floorNumber: { bsonType: ['int', 'double', 'number'] },
                x: { bsonType: ['int', 'double', 'number'] },
                y: { bsonType: ['int', 'double', 'number'] },
                wing: { bsonType: 'string' }
              }
            },
            hardwareSpecs: { bsonType: 'object' },
            ergonomicTags: { bsonType: 'array' }
          }
        }
      }
    });
  }

  if (!existingCollections.includes('amenity_catalog')) {
    await db.createCollection('amenity_catalog');
  }

  if (!existingCollections.includes('sensor_telemetry')) {
    await db.createCollection('sensor_telemetry');
  }

  // Indexes for fast lookups & aggregations
  await db.collection('workspace_profiles').createIndex({ resourceCode: 1 }, { unique: true });
  await db.collection('workspace_profiles').createIndex({ officeCode: 1, zoneCode: 1, resourceType: 1 });
  await db.collection('workspace_profiles').createIndex({ ergonomicTags: 1 });

  await db.collection('amenity_catalog').createIndex({ amenityCode: 1 }, { unique: true });
  await db.collection('sensor_telemetry').createIndex({ resourceCode: 1, recordedAt: -1 });
  await db.collection('sensor_telemetry').createIndex({ zoneCode: 1, recordedAt: -1 });

  // Seed amenity_catalog idempotently
  const amenities = [
    {
      amenityCode: 'DUAL_MON',
      name: 'Dual 27-inch 4K Monitors',
      category: 'COMPUTE_DISPLAY',
      flexibleSpecs: { resolution: '3840x2160', refreshHz: 60, daisyChain: true, ports: ['DP 1.4', 'HDMI 2.1', 'USB-C'] }
    },
    {
      amenityCode: 'DOCK_USBC',
      name: 'USB-C 100W Thunderbolt Dock',
      category: 'CONNECTIVITY',
      flexibleSpecs: { powerDeliveryWatts: 100, thunderboltVersion: 4, ethernetGbps: 2.5 }
    },
    {
      amenityCode: 'CONF_4K',
      name: '4K PTZ Video Conferencing Bar',
      category: 'AV_CONFERENCING',
      flexibleSpecs: { opticalZoom: '5x', beamformingMics: 8, platforms: ['Zoom', 'Teams', 'Meet'], autoFraming: true }
    },
    {
      amenityCode: 'STAND_FRAME',
      name: 'Motorized Sit-Stand Frame',
      category: 'ERGONOMICS',
      flexibleSpecs: { minHeightCm: 65, maxHeightCm: 125, memoryPresets: 4, antiCollisionSensor: true }
    },
    {
      amenityCode: 'SOUNDPROOF',
      name: 'Acoustic Soundproofing Panel',
      category: 'ERGONOMICS',
      flexibleSpecs: { nrcRating: 0.85, attenuationDb: 34, material: 'Recycled PET Felt' }
    }
  ];

  for (const am of amenities) {
    await db.collection('amenity_catalog').updateOne(
      { amenityCode: am.amenityCode },
      { $setOnInsert: am },
      { upsert: true }
    );
  }

  // Seed workspace_profiles for all 45 MySQL resources idempotently
  const deskCodes = [];
  for (let i = 1; i <= 30; i++) {
    const code = `DESK-${100 + i}`;
    const officeCode = i <= 12 || i === 30 ? 'BLR-HQ' : i <= 21 ? 'HYD-TECH' : 'PUN-HUB';
    const floorNumber = i <= 6 || (i >= 13 && i <= 17) || (i >= 22 && i <= 26) || i === 30 ? 1 : 2;
    const zoneCode =
      i <= 6 || i === 30 ? 'BLR-F1-FLEX' :
      i <= 10 ? 'BLR-F2-QUIET' :
      i <= 12 ? 'BLR-F2-COLLAB' :
      i <= 17 ? 'HYD-F1-FLEX' :
      i <= 19 ? 'HYD-F1-COLLAB' :
      i <= 21 ? 'HYD-F2-QUIET' :
      i <= 26 ? 'PUN-F1-FLEX' : 'PUN-F2-QUIET';

    deskCodes.push({
      resourceCode: code,
      resourceType: 'DESK',
      officeCode,
      zoneCode,
      layoutCoords: { floorNumber, x: 10 + (i % 6) * 8, y: 12 + Math.floor(i / 6) * 6, wing: floorNumber === 1 ? 'East' : 'West' },
      hardwareSpecs: {
        monitorSetup: i % 3 === 0 ? 'Single 34in Ultrawide' : 'Dual 27in 4K',
        dockWattage: i === 15 || i === 24 || i === 30 ? 0 : 100,
        chairModel: 'Herman Miller Sayl',
        standingMotor: [5, 6, 16, 17, 25].includes(i),
        powerOutlets: { acSockets: 2, usbCPorts: 2 }
      },
      ergonomicTags: [
        ...(i % 2 === 1 ? ['window-view', 'natural-light'] : ['interior-quiet']),
        ...([5, 6, 16, 17, 25].includes(i) ? ['sit-stand'] : []),
        ...([10, 26].includes(i) ? ['wheelchair-accessible'] : [])
      ],
      maintenanceHistory: i === 30
        ? [{ date: '2026-11-20', issue: 'Faulty Thunderbolt dock port', status: 'OPEN', technician: 'Ananya Iyer' }]
        : [{ date: '2026-10-15', issue: 'Routine ergonomic calibration', status: 'RESOLVED', technician: 'Harshvardhan Roy' }],
      updatedAt: new Date()
    });
  }

  const roomDefs = [
    { code: 'ROOM-101', office: 'BLR-HQ', floor: 1, zone: 'BLR-F1-MEET', cap: 30, av: 'Poly Studio X70 + Ceiling Array', tags: ['townhall', 'wheelchair-accessible', '4k-av'] },
    { code: 'ROOM-102', office: 'HYD-TECH', floor: 2, zone: 'HYD-F2-EXEC', cap: 24, av: 'Logitech Rally Bar + Dual Mic Pods', tags: ['executive', 'acoustic-treated', '4k-av'] },
    { code: 'ROOM-201', office: 'PUN-HUB', floor: 2, zone: 'PUN-F2-TRAIN', cap: 22, av: 'Laser Projector + 24 PoE Drops', tags: ['training-lab', 'wired-lan'] },
    { code: 'ROOM-202', office: 'BLR-HQ', floor: 2, zone: 'BLR-F2-COLLAB', cap: 20, av: 'Interactive 75in Touch Display', tags: ['design-sprint', 'wheelchair-accessible'] },
    { code: 'ROOM-203', office: 'BLR-HQ', floor: 1, zone: 'BLR-F1-MEET', cap: 12, av: 'Meet Bar Pro', tags: ['agile-sprint', 'whiteboard'] },
    { code: 'ROOM-204', office: 'BLR-HQ', floor: 1, zone: 'BLR-F1-MEET', cap: 4, av: 'Huddle Cam HD', tags: ['huddle', 'acoustic-treated'] },
    { code: 'ROOM-205', office: 'BLR-HQ', floor: 2, zone: 'BLR-F2-COLLAB', cap: 14, av: 'Dual Display War Room Kit', tags: ['war-room', '4k-av'] },
    { code: 'ROOM-206', office: 'HYD-TECH', floor: 1, zone: 'HYD-F1-COLLAB', cap: 10, av: 'Meet Bar Standard', tags: ['scrum', 'whiteboard'] },
    { code: 'ROOM-207', office: 'HYD-TECH', floor: 1, zone: 'HYD-F1-COLLAB', cap: 4, av: 'Ring Light Webcam', tags: ['huddle', 'acoustic-treated'] },
    { code: 'ROOM-208', office: 'HYD-TECH', floor: 2, zone: 'HYD-F2-EXEC', cap: 6, av: 'Executive Glass Conferencing', tags: ['executive', 'privacy-glass'] },
    { code: 'ROOM-209', office: 'HYD-TECH', floor: 2, zone: 'HYD-F2-QUIET', cap: 2, av: 'Solo Studio Pod', tags: ['soundproof', 'calls'] },
    { code: 'ROOM-301', office: 'PUN-HUB', floor: 1, zone: 'PUN-F1-MEET', cap: 16, av: 'Poly Bar + Wireless Share', tags: ['client-facing', '4k-av'] },
    { code: 'ROOM-302', office: 'PUN-HUB', floor: 1, zone: 'PUN-F1-MEET', cap: 4, av: 'Huddle Pod Kit', tags: ['huddle', 'acoustic-treated'] },
    { code: 'ROOM-303', office: 'PUN-HUB', floor: 2, zone: 'PUN-F2-TRAIN', cap: 18, av: 'Workshop Dual Projector', tags: ['workshop', 'whiteboard'] },
    { code: 'ROOM-305', office: 'PUN-HUB', floor: 1, zone: 'PUN-F1-MEET', cap: 8, av: 'AV Upgrade Pending', tags: ['maintenance'] }
  ];

  const roomDocs = roomDefs.map((r, idx) => ({
    resourceCode: r.code,
    resourceType: 'ROOM',
    officeCode: r.office,
    zoneCode: r.zone,
    layoutCoords: { floorNumber: r.floor, x: 50 + idx * 4, y: 20 + (idx % 4) * 10, wing: 'Central' },
    hardwareSpecs: {
      avSystem: r.av,
      ratedCapacity: r.cap,
      wirelessCasting: ['AirPlay', 'Miracast', 'HDMI-In'],
      airQualitySensor: true,
      lightingPreset: r.cap >= 20 ? 'Presentation + Stage' : 'Adaptive Daylight'
    },
    ergonomicTags: r.tags,
    maintenanceHistory: r.code === 'ROOM-305'
      ? [{ date: '2026-11-22', issue: 'Replacing AV matrix switcher', status: 'OPEN', technician: 'Ananya Iyer' }]
      : [],
    updatedAt: new Date()
  }));

  for (const doc of [...deskCodes, ...roomDocs]) {
    await db.collection('workspace_profiles').updateOne(
      { resourceCode: doc.resourceCode },
      { $setOnInsert: doc },
      { upsert: true }
    );
  }

  // Seed sensor_telemetry (90 environmental & presence snapshots if empty)
  const telemetryCount = await db.collection('sensor_telemetry').countDocuments();
  if (telemetryCount === 0) {
    const telemetryDocs = [];
    const now = Date.now();
    const allProfiles = [...deskCodes.slice(0, 20), ...roomDocs.slice(0, 10)];
    allProfiles.forEach((p, idx) => {
      for (let snap = 0; snap < 3; snap++) {
        telemetryDocs.push({
          resourceCode: p.resourceCode,
          officeCode: p.officeCode,
          zoneCode: p.zoneCode,
          recordedAt: new Date(now - (snap * 3600 * 1000) - idx * 60000),
          co2Ppm: 420 + ((idx * 17 + snap * 35) % 450),
          tempCelsius: Number((21.5 + ((idx + snap) % 5) * 0.6).toFixed(1)),
          noiseDb: p.zoneCode.includes('QUIET') ? 34 + (idx % 6) : 46 + (idx % 14),
          detectedOccupied: (idx + snap) % 3 !== 0,
          sensorSource: p.resourceType === 'ROOM' ? 'Ceiling-PIR+CO2' : 'UnderDesk-PIR'
        });
      }
    });
    await db.collection('sensor_telemetry').insertMany(telemetryDocs);
  }
}

module.exports = { setupAndSeedMongo };

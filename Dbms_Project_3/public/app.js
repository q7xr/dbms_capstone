async function api(url, options = {}) {
  const res = await fetch(url, {
    headers: { 'Content-Type': 'application/json' },
    ...options
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.error || `HTTP ${res.status}`);
  }
  return data;
}

function toMysqlDt(localVal) {
  if (!localVal) return '';
  return localVal.replace('T', ' ') + (localVal.length === 16 ? ':00' : '');
}

function defaultTomorrowSlot(hourStart, hourEnd) {
  const d = new Date(Date.now() + 86400000);
  const yyyy = d.getFullYear();
  const mm = String(d.getMonth() + 1).padStart(2, '0');
  const dd = String(d.getDate()).padStart(2, '0');
  return {
    start: `${yyyy}-${mm}-${dd}T${String(hourStart).padStart(2, '0')}:00`,
    end: `${yyyy}-${mm}-${dd}T${String(hourEnd).padStart(2, '0')}:00`
  };
}

function renderTable(containerId, columns, rows) {
  const el = document.getElementById(containerId);
  if (!rows || rows.length === 0) {
    el.innerHTML = '<p class="muted">No records found.</p>';
    return;
  }
  const thead = `<thead><tr>${columns.map((c) => `<th>${c.label}</th>`).join('')}</tr></thead>`;
  const tbody = rows.map((row) =>
    `<tr>${columns.map((c) => `<td>${c.render ? c.render(row) : (row[c.key] ?? '-')}</td>`).join('')}</tr>`
  ).join('');
  el.innerHTML = `<table>${thead}<tbody>${tbody}</tbody></table>`;
}

async function loadHealth() {
  const strip = document.getElementById('healthStrip');
  try {
    const h = await api('/api/health');
    strip.innerHTML = `
      <span class="pill ${h.mysql?.ok ? 'pill-ok' : 'pill-bad'}">MySQL: ${h.mysql?.ok ? h.mysql.db : 'DOWN'}</span>
      <span class="pill ${h.mongo?.ok ? 'pill-ok' : 'pill-bad'}">MongoDB: ${h.mongo?.ok ? h.mongo.db : 'DOWN'}</span>
    `;
  } catch (err) {
    strip.innerHTML = `<span class="pill pill-bad">Health Error: ${err.message}</span>`;
  }
}

async function loadOverviewAndAnalytics() {
  const data = await api('/api/analytics/dashboard');
  const k = data.kpis;
  const kpis = [
    ['Active Resources', `${k.activeResources} (${k.activeDesks}D / ${k.activeRooms}R)`],
    ['Active Employees', k.activeEmployees],
    ['Total Bookings', k.totalBookings],
    ['Confirmed Upcoming', k.confirmedBookings],
    ['Checked-In Now', k.checkedInNow],
    ['No-Show / Cancelled', `${k.noShowBookings} / ${k.cancelledBookings}`]
  ];
  document.getElementById('kpiGrid').innerHTML = kpis.map(([label, val]) => `
    <div class="kpi-card">
      <div class="kpi-label">${label}</div>
      <div class="kpi-value">${val}</div>
    </div>
  `).join('');

  renderTable('zoneRankTable', [
    { key: 'utilizationRank', label: 'Rank' },
    { key: 'officeCode', label: 'Office' },
    { key: 'zoneCode', label: 'Zone' },
    { key: 'zoneCategory', label: 'Category' },
    { key: 'resourceCount', label: 'Assets' },
    { key: 'occupyingBookings', label: 'Bookings' },
    { key: 'bookedHours', label: 'Booked Hrs' },
    { key: 'occupiedHours', label: 'Occupied Hrs' }
  ], data.zoneRankings);

  const maxBookings = Math.max(...data.peakHours.map((p) => p.totalBookings), 1);
  document.getElementById('peakHoursChart').innerHTML = data.peakHours.map((p) => `
    <div class="bar-row">
      <span>${p.hourLabel}:00</span>
      <div class="bar-track"><div class="bar-fill" style="width:${(p.totalBookings / maxBookings) * 100}%"></div></div>
      <span>${p.totalBookings} (${p.sharePct}%)</span>
    </div>
  `).join('');

  renderTable('dailyOccupancyTable', [
    { key: 'bookingDate', label: 'Date' },
    { key: 'isoYearWeek', label: 'ISO Week' },
    { key: 'bookingsCount', label: 'Bookings' },
    { key: 'bookedHours', label: 'Booked Hrs' },
    { key: 'actualHours', label: 'Actual Hrs' },
    { key: 'rolling7dAvgHours', label: '7-Day Rolling Avg (Hrs)' }
  ], data.dailyOccupancy);

  renderTable('noShowEmpTable', [
    { key: 'empCode', label: 'Emp Code' },
    { key: 'fullName', label: 'Employee' },
    { key: 'deptName', label: 'Department' },
    { key: 'uncheckedReservations', label: 'Unchecked' },
    { key: 'noShowCount', label: 'No-Shows' }
  ], data.noShowEmployees);

  renderTable('belowAvgTable', [
    { key: 'resourceCode', label: 'Resource' },
    { key: 'resourceType', label: 'Type' },
    { key: 'zoneCode', label: 'Zone' },
    { key: 'bookedHours', label: 'Booked Hrs' },
    { key: 'fleetAvgHours', label: 'Fleet Avg Hrs' }
  ], data.belowAverageResources);
}

async function loadEmployeesDropdown() {
  const emps = await api('/api/workspaces/employees');
  const sel = document.getElementById('bookEmpId');
  sel.innerHTML = emps.map((e) =>
    `<option value="${e.emp_id}">${e.emp_code} - ${e.full_name} (${e.dept_code})${e.is_active ? '' : ' [INACTIVE]'}</option>`
  ).join('');
}

async function loadCurrentAvailability() {
  const rows = await api('/api/workspaces/availability/current');
  renderTable('currentViewTable', [
    { key: 'resource_code', label: 'Code' },
    { key: 'resource_type', label: 'Type' },
    { key: 'capacity', label: 'Cap' },
    {
      key: 'live_availability_status',
      label: 'Live Status',
      render: (r) => {
        const cls = r.live_availability_status === 'AVAILABLE' ? 'pill-ok' :
          r.live_availability_status === 'UNAVAILABLE' ? 'pill-bad' : 'pill-warn';
        return `<span class="pill ${cls}">${r.live_availability_status}</span>`;
      }
    },
    {
      key: 'mongoProfile',
      label: 'Mongo Tags',
      render: (r) => r.mongoProfile?.ergonomicTags?.join(', ') || '-'
    }
  ], rows);
}

async function runAvailabilitySearch() {
  const start = toMysqlDt(document.getElementById('searchStart').value);
  const end = toMysqlDt(document.getElementById('searchEnd').value);
  const minCap = document.getElementById('searchMinCap').value || 1;
  const type = document.getElementById('searchType').value;
  const office = document.getElementById('searchOffice').value;

  const qs = new URLSearchParams({ startTime: start, endTime: end, minCapacity: minCap });
  if (type) qs.set('resourceType', type);
  if (office) qs.set('officeCode', office);

  const rows = await api(`/api/workspaces/availability/search?${qs.toString()}`);
  renderTable('searchResults', [
    { key: 'resource_id', label: 'ID' },
    { key: 'resource_code', label: 'Code' },
    { key: 'resource_name', label: 'Name' },
    { key: 'resource_type', label: 'Type' },
    { key: 'office_code', label: 'Office' },
    { key: 'capacity', label: 'Capacity' },
    { key: 'amenities', label: 'Amenities' },
    {
      key: 'action',
      label: 'Select',
      render: (r) => `<button class="btn btn-sm btn-primary" onclick="prefillBooking(${r.resource_id}, ${r.capacity})">Book</button>`
    }
  ], rows);
}

window.prefillBooking = (resourceId, cap) => {
  document.getElementById('bookResourceId').value = resourceId;
  document.getElementById('bookStart').value = document.getElementById('searchStart').value;
  document.getElementById('bookEnd').value = document.getElementById('searchEnd').value;
  document.getElementById('bookAttendees').value = cap > 1 ? Math.min(cap, 4) : 1;
};

async function loadBookings() {
  const status = document.getElementById('bookingStatusFilter').value;
  const qs = status ? `?status=${encodeURIComponent(status)}&limit=40` : '?limit=40';
  const rows = await api(`/api/bookings${qs}`);
  renderTable('bookingsTable', [
    { key: 'booking_ref', label: 'Ref' },
    { key: 'employee_name', label: 'Employee' },
    { key: 'resource_code', label: 'Resource' },
    { key: 'start_time', label: 'Start' },
    { key: 'end_time', label: 'End' },
    { key: 'booking_status', label: 'Status' },
    {
      key: 'actions',
      label: 'Actions',
      render: (r) => {
        if (r.booking_status === 'CONFIRMED') {
          return `
            <button class="btn btn-sm btn-primary" onclick="doCheckIn(${r.booking_id})">Check-In</button>
            <button class="btn btn-sm btn-danger" onclick="doCancel(${r.booking_id}, ${r.emp_id})">Cancel</button>
          `;
        }
        if (r.booking_status === 'CHECKED_IN') {
          return `<button class="btn btn-sm btn-secondary" onclick="doCheckOut(${r.booking_id})">Check-Out</button>`;
        }
        return r.cancellation_reason || r.access_method || '-';
      }
    }
  ], rows);
}

window.doCheckIn = async (bookingId) => {
  await api(`/api/bookings/${bookingId}/checkin`, { method: 'POST', body: JSON.stringify({ accessMethod: 'BADGE_RFID' }) });
  await Promise.all([loadBookings(), loadOverviewAndAnalytics(), loadCurrentAvailability()]);
};

window.doCheckOut = async (bookingId) => {
  await api(`/api/bookings/${bookingId}/checkout`, { method: 'POST' });
  await Promise.all([loadBookings(), loadOverviewAndAnalytics(), loadCurrentAvailability()]);
};

window.doCancel = async (bookingId, empId) => {
  await api(`/api/bookings/${bookingId}/cancel`, {
    method: 'POST',
    body: JSON.stringify({ cancelledByEmpId: empId, reason: 'Cancelled via Dashboard' })
  });
  await Promise.all([loadBookings(), loadOverviewAndAnalytics(), loadCurrentAvailability()]);
};

async function loadMongoInsights() {
  const data = await api('/api/analytics/mongo-insights');
  renderTable('mongoEnvTable', [
    { key: 'officeCode', label: 'Office' },
    { key: 'zoneCode', label: 'Zone' },
    { key: 'avgCo2Ppm', label: 'Avg CO2 (ppm)' },
    { key: 'avgTempCelsius', label: 'Avg Temp (C)' },
    { key: 'avgNoiseDb', label: 'Avg Noise (dB)' },
    { key: 'sensorOccupancyPct', label: 'Sensor Occ %' }
  ], data.zoneEnvironment);

  renderTable('crossStoreTable', [
    { key: 'resourceCode', label: 'Resource' },
    { key: 'mysqlStatus', label: 'MySQL Live' },
    { key: 'sensorOccupied', label: 'Sensor Occupied' },
    { key: 'historicalNoShows', label: 'No-Shows' },
    { key: 'reconciliationFlag', label: 'Cross-Store Flag' }
  ], data.crossStoreAlerts);
}

async function refreshMart() {
  const rows = await api('/api/analytics/mart/refresh', { method: 'POST' });
  renderTable('martTable', [
    { key: 'officeCode', label: 'Office' },
    { key: 'zoneCode', label: 'Zone' },
    { key: 'factRows', label: 'Fact Rows' },
    { key: 'totalBookings', label: 'Total Bookings' },
    { key: 'bookedMinutes', label: 'Booked Mins' },
    { key: 'actualOccupiedMinutes', label: 'Occupied Mins' },
    { key: 'avgUtilizationPct', label: 'Avg Util %' }
  ], rows);
}

function setupTabs() {
  document.querySelectorAll('.tab').forEach((btn) => {
    btn.addEventListener('click', () => {
      document.querySelectorAll('.tab').forEach((b) => b.classList.remove('active'));
      document.querySelectorAll('.tab-panel').forEach((p) => p.classList.remove('active'));
      btn.classList.add('active');
      document.getElementById(`tab-${btn.dataset.tab}`).classList.add('active');
    });
  });
}

document.addEventListener('DOMContentLoaded', async () => {
  setupTabs();
  const slot = defaultTomorrowSlot(10, 12);
  document.getElementById('searchStart').value = slot.start;
  document.getElementById('searchEnd').value = slot.end;
  document.getElementById('bookStart').value = slot.start;
  document.getElementById('bookEnd').value = slot.end;

  document.getElementById('btnPresetCap20').addEventListener('click', () => {
    document.getElementById('searchMinCap').value = 20;
    document.getElementById('searchType').value = 'ROOM';
    runAvailabilitySearch();
  });

  document.getElementById('searchForm').addEventListener('submit', (e) => {
    e.preventDefault();
    runAvailabilitySearch();
  });

  document.getElementById('bookingForm').addEventListener('submit', async (e) => {
    e.preventDefault();
    const fb = document.getElementById('bookingFeedback');
    try {
      const res = await api('/api/bookings', {
        method: 'POST',
        body: JSON.stringify({
          empId: document.getElementById('bookEmpId').value,
          resourceId: document.getElementById('bookResourceId').value,
          startTime: toMysqlDt(document.getElementById('bookStart').value),
          endTime: toMysqlDt(document.getElementById('bookEnd').value),
          attendeeCount: document.getElementById('bookAttendees').value,
          purpose: document.getElementById('bookPurpose').value
        })
      });
      fb.className = 'feedback ok';
      fb.textContent = `${res.statusMsg} (Ref: ${res.bookingRef})`;
      await Promise.all([loadBookings(), loadOverviewAndAnalytics(), runAvailabilitySearch()]);
    } catch (err) {
      fb.className = 'feedback err';
      fb.textContent = err.message;
    }
  });

  document.getElementById('btnRefreshOverview').addEventListener('click', loadOverviewAndAnalytics);
  document.getElementById('btnLoadCurrentView').addEventListener('click', loadCurrentAvailability);
  document.getElementById('btnReloadBookings').addEventListener('click', loadBookings);
  document.getElementById('bookingStatusFilter').addEventListener('change', loadBookings);

  document.getElementById('btnNoShowSweep').addEventListener('click', async () => {
    const res = await api('/api/bookings/noshow-sweep', { method: 'POST', body: JSON.stringify({}) });
    const fb = document.getElementById('sweepFeedback');
    fb.className = 'feedback ok';
    fb.textContent = `Cursor sweep completed: ${res.sweptCount} overdue confirmed booking(s) transitioned to NO_SHOW.`;
    await Promise.all([loadBookings(), loadOverviewAndAnalytics()]);
  });

  document.getElementById('btnRunConcurrency').addEventListener('click', async () => {
    const out = document.getElementById('concurrencyOutput');
    out.textContent = 'Running two concurrent MySQL transactions on DESK-102...';
    const res = await api('/api/bookings/concurrency-demo', { method: 'POST', body: JSON.stringify({}) });
    out.innerHTML = res.timeline.map((t) =>
      `<div class="timeline-item"><strong>[${t.session}]</strong> ${t.event}</div>`
    ).join('') + `<div class="timeline-item"><strong>Result:</strong> Session A=${res.sessionA.outcome}, Session B=${res.sessionB.outcome}</div>`;
  });

  document.getElementById('btnRefreshMart').addEventListener('click', refreshMart);
  document.getElementById('btnReloadMongo').addEventListener('click', loadMongoInsights);

  document.getElementById('mongoUpdateForm').addEventListener('submit', async (e) => {
    e.preventDefault();
    const code = document.getElementById('mongoResCode').value.trim();
    const issue = document.getElementById('mongoMaintIssue').value.trim();
    const status = document.getElementById('mongoMaintStatus').value;
    const updated = await api(`/api/workspaces/profiles/${encodeURIComponent(code)}`, {
      method: 'PATCH',
      body: JSON.stringify({ maintenanceEntry: { issue, status, technician: 'Admin UI' } })
    });
    const fb = document.getElementById('mongoUpdateFeedback');
    fb.className = 'feedback ok';
    fb.textContent = `Updated MongoDB profile ${updated.resourceCode} (maintenance entries: ${updated.maintenanceHistory.length}).`;
    await loadMongoInsights();
  });

  document.querySelectorAll('[data-payload]').forEach((btn) => {
    btn.addEventListener('click', () => {
      document.getElementById('sqliInput').value = btn.dataset.payload;
      document.getElementById('sqliForm').dispatchEvent(new Event('submit'));
    });
  });

  document.getElementById('sqliForm').addEventListener('submit', async (e) => {
    e.preventDefault();
    const q = document.getElementById('sqliInput').value;
    const res = await api(`/api/security/safe-search?q=${encodeURIComponent(q)}`);
    document.getElementById('sqliOutput').textContent = JSON.stringify(res, null, 2);
  });

  document.getElementById('btnVerifyRbac').addEventListener('click', async () => {
    const rows = await api('/api/security/rbac-verify');
    renderTable('rbacTable', [
      { key: 'role', label: 'MySQL Role' },
      { key: 'user', label: 'DB User' },
      {
        key: 'readCheck',
        label: 'Authorized Read',
        render: (r) => r.allowedReadCount ?? r.allowedAnalyticsMartCount ?? r.allowedAccessLogCount ?? r.allowedAuditLogCount
      },
      {
        key: 'blockedAction',
        label: 'Least-Privilege Enforcement',
        render: (r) => {
          const ok = r.deleteBookingBlocked ?? r.modifyRoomCapacityBlocked ?? r.globalDropDbBlocked;
          return `<span class="pill ${ok ? 'pill-ok' : 'pill-bad'}">${ok ? 'DENIED AS EXPECTED' : 'FAILED'}</span>`;
        }
      }
    ], rows);
  });

  await Promise.allSettled([
    loadHealth(),
    loadOverviewAndAnalytics(),
    loadEmployeesDropdown(),
    loadCurrentAvailability(),
    runAvailabilitySearch(),
    loadBookings(),
    refreshMart(),
    loadMongoInsights()
  ]);
});

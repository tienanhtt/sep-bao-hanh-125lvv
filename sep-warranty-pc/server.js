const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const { execFile } = require('child_process');

const PORT = 8787;
const APP_DIR = __dirname;
const ANALYZER_DIR = path.resolve(APP_DIR, '..', 'sep-analyzer');
const ORDERS_PATH = path.join(ANALYZER_DIR, 'sep_android_latest.json');
const FB_CONFIG_PATH = path.join(ANALYZER_DIR, 'firebase_sync_config.json');
const NOTES_PATH = path.join(APP_DIR, 'pc_notes.json');
const META_PATH = path.join(APP_DIR, 'pc_meta.json');

function readJsonSafe(filePath, fallback) {
  try {
    if (!fs.existsSync(filePath)) return fallback;
    const raw = fs.readFileSync(filePath, 'utf8').replace(/^\uFEFF/, '').trim();
    if (!raw) return fallback;
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

function writeJsonSafe(filePath, data) {
  fs.writeFileSync(filePath, JSON.stringify(data, null, 2), 'utf8');
}

function httpsRequest(urlStr, method, headers, bodyStr) {
  return new Promise((resolve, reject) => {
    const u = new URL(urlStr);
    const req = https.request(
      {
        hostname: u.hostname,
        path: u.pathname + u.search,
        method,
        headers: {
          ...headers,
          ...(bodyStr ? { 'Content-Length': Buffer.byteLength(bodyStr, 'utf8') } : {})
        }
      },
      (res) => {
        let chunks = '';
        res.setEncoding('utf8');
        res.on('data', (d) => (chunks += d));
        res.on('end', () => resolve({ status: res.statusCode, body: chunks }));
      }
    );
    req.on('error', reject);
    if (bodyStr) req.write(bodyStr, 'utf8');
    req.end();
  });
}

async function pullFromFirestore() {
  const cfg = readJsonSafe(FB_CONFIG_PATH, null);
  if (!cfg || !cfg.projectId || !cfg.webApiKey) {
    throw new Error('Không tìm thấy firebase_sync_config.json trong sep-analyzer.');
  }
  const shopDocId = cfg.shopDocId || 'CPS-HCM-Q09-125LVV';
  let idToken = '';
  if (cfg.syncEmail && cfg.syncPassword) {
    const authRes = await httpsRequest(
      `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${cfg.webApiKey}`,
      'POST',
      { 'Content-Type': 'application/json' },
      JSON.stringify({ email: cfg.syncEmail, password: cfg.syncPassword, returnSecureToken: true })
    );
    if (authRes.status < 200 || authRes.status >= 300) {
      throw new Error(`Firebase Auth lỗi (${authRes.status})`);
    }
    idToken = JSON.parse(authRes.body).idToken || '';
  }

  const docRes = await httpsRequest(
    `https://firestore.googleapis.com/v1/projects/${cfg.projectId}/databases/(default)/documents/shops/${shopDocId}`,
    'GET',
    idToken ? { Authorization: `Bearer ${idToken}` } : {},
    null
  );
  if (docRes.status < 200 || docRes.status >= 300) {
    throw new Error(`Firestore lỗi (${docRes.status})`);
  }
  const fields = (JSON.parse(docRes.body).fields) || {};
  const updatedAt = fields.updatedAt?.stringValue || '';
  const shiftLabel = fields.shiftLabel?.stringValue || 'CLOUD';
  const ordersJson = fields.ordersJson?.stringValue || '[]';
  const orders = JSON.parse(ordersJson);
  fs.writeFileSync(ORDERS_PATH, JSON.stringify(orders), 'utf8');
  writeJsonSafe(META_PATH, { updatedAt, shiftLabel, count: orders.length });
  return { updatedAt, shiftLabel, count: orders.length, orders };
}

function runPowerShell(scriptPath, args) {
  return new Promise((resolve, reject) => {
    execFile(
      'powershell.exe',
      ['-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', scriptPath, ...args],
      { windowsHide: true, timeout: 180000 },
      (err, stdout, stderr) => {
        if (err) return reject(new Error(stderr || stdout || err.message));
        resolve((stdout || '').trim());
      }
    );
  });
}

let sepBusy = false;

function sendJson(res, code, obj) {
  const body = JSON.stringify(obj);
  res.writeHead(code, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store'
  });
  res.end(body);
}

function readRequestBody(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.setEncoding('utf8');
    req.on('data', (c) => (data += c));
    req.on('end', () => resolve(data));
    req.on('error', reject);
  });
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`);

  if (req.method === 'GET' && (url.pathname === '/' || url.pathname === '/index.html')) {
    const html = fs.readFileSync(path.join(APP_DIR, 'index.html'), 'utf8');
    res.writeHead(200, { 'Content-Type': 'text/html; charset=utf-8' });
    return res.end(html);
  }

  if (req.method === 'GET' && url.pathname === '/doggo.jpg') {
    const imgPath = path.join(APP_DIR, 'doggo.jpg');
    if (fs.existsSync(imgPath)) {
      res.writeHead(200, { 'Content-Type': 'image/jpeg', 'Cache-Control': 'public, max-age=86400' });
      return fs.createReadStream(imgPath).pipe(res);
    }
    if (req.method === 'POST' && url.pathname === '/api/run-work-check') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác SEP khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const workScript = path.join(ANALYZER_DIR, 'run_manual_work_check.ps1');
      const out = await runPowerShell(workScript, ['-ShiftLabel', 'KT CÔNG VIỆC']);
      const orders = readJsonSafe(ORDERS_PATH, []);
      const now = new Date();
      const updatedAt = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
      const meta = { updatedAt, shiftLabel: 'KT CÔNG VIỆC (PC APP)', count: orders.length };
      writeJsonSafe(META_PATH, meta);
      return sendJson(res, 200, { ok: true, output: out, ...meta, orders });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/run-courses-check') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const courseScript = path.join(ANALYZER_DIR, 'run_manual_courses_check.ps1');
      const out = await runPowerShell(courseScript, []);
      return sendJson(res, 200, { ok: true, output: out });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  res.writeHead(404);
    return res.end();
  }

  if (req.method === 'GET' && url.pathname === '/api/state') {
    const orders = readJsonSafe(ORDERS_PATH, []);
    const notes = readJsonSafe(NOTES_PATH, {});
    const meta = readJsonSafe(META_PATH, { updatedAt: '', shiftLabel: 'LOCAL' });
    return sendJson(res, 200, { orders, notes, meta });
  }

  if (req.method === 'POST' && url.pathname === '/api/notes') {
    try {
      const body = JSON.parse(await readRequestBody(req));
      const notes = readJsonSafe(NOTES_PATH, {});
      if (body.so) {
        const soKey = String(body.so).toUpperCase();
        notes[soKey] = body.note;
        writeJsonSafe(NOTES_PATH, notes);
        if (body.note && body.note.stockRequestedAt) {
          const reqPath = path.join(ANALYZER_DIR, 'stock_request_state.json');
          const reqState = readJsonSafe(reqPath, {});
          const prev = reqState[soKey] || {};
          reqState[soKey] = {
            so: soKey,
            requested_at: body.note.stockRequestedAt,
            requested_iso: body.note.stockRequestedIso || '',
            eta_days: typeof body.note.stockRequestEtaDays === 'number' ? body.note.stockRequestEtaDays : 3,
            region_label: body.note.stockRequestRegionLabel || '',
            notified_arrived: prev.requested_at === body.note.stockRequestedAt ? !!prev.notified_arrived : false
          };
          writeJsonSafe(reqPath, reqState);
        }
      }
      return sendJson(res, 200, { ok: true, notes });
    } catch (e) {
      return sendJson(res, 400, { ok: false, error: e.message });
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/sync-cloud') {
    try {
      const result = await pullFromFirestore();
      return sendJson(res, 200, { ok: true, ...result });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/sync-sep') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác SEP khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const refreshScript = path.join(ANALYZER_DIR, 'sep_refresh_warranty.ps1');
      const analyzeScript = path.join(ANALYZER_DIR, 'sync_app_sep.ps1');
      await runPowerShell(refreshScript, ['-MonthsBack', '12', '-ClearSoAndImei']);
      const out = await runPowerShell(analyzeScript, ['-ShiftLabel', 'PC APP']);
      const orders = readJsonSafe(ORDERS_PATH, []);
      const now = new Date();
      const updatedAt = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
      const meta = { updatedAt, shiftLabel: 'PC APP (SEP+LARK)', count: orders.length };
      writeJsonSafe(META_PATH, meta);
      return sendJson(res, 200, { ok: true, output: out, ...meta, orders });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/check-stock') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác SEP khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const refreshScript = path.join(ANALYZER_DIR, 'sep_refresh_warranty.ps1');
      const analyzeScript = path.join(ANALYZER_DIR, 'sync_app_sep.ps1');
      await runPowerShell(refreshScript, ['-MonthsBack', '12', '-ClearSoAndImei']);
      const out = await runPowerShell(analyzeScript, ['-ShiftLabel', 'CHECK-KHO', '-CheckStock']);
      const orders = readJsonSafe(ORDERS_PATH, []);
      const now = new Date();
      const updatedAt = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
      const meta = { updatedAt, shiftLabel: 'CHECK-KHO (PC APP)', count: orders.length };
      writeJsonSafe(META_PATH, meta);
      return sendJson(res, 200, { ok: true, output: out, ...meta, orders });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/run-work-check') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác SEP khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const workScript = path.join(ANALYZER_DIR, 'run_manual_work_check.ps1');
      const out = await runPowerShell(workScript, ['-ShiftLabel', 'KT CÔNG VIỆC']);
      const orders = readJsonSafe(ORDERS_PATH, []);
      const now = new Date();
      const updatedAt = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
      const meta = { updatedAt, shiftLabel: 'KT CÔNG VIỆC (PC APP)', count: orders.length };
      writeJsonSafe(META_PATH, meta);
      return sendJson(res, 200, { ok: true, output: out, ...meta, orders });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  if (req.method === 'POST' && url.pathname === '/api/run-courses-check') {
    if (sepBusy) return sendJson(res, 409, { ok: false, error: 'Đang có thao tác khác chạy, vui lòng đợi vài giây...' });
    sepBusy = true;
    try {
      const courseScript = path.join(ANALYZER_DIR, 'run_manual_courses_check.ps1');
      const out = await runPowerShell(courseScript, []);
      return sendJson(res, 200, { ok: true, output: out });
    } catch (e) {
      return sendJson(res, 500, { ok: false, error: e.message });
    } finally {
      sepBusy = false;
    }
  }

  res.writeHead(404);
  res.end('Not Found');
});

let cachedIdToken = '';
let cachedTokenExp = 0;

async function getFirebaseToken(cfg) {
  if (cachedIdToken && Date.now() < cachedTokenExp) return cachedIdToken;
  if (!cfg || !cfg.syncEmail || !cfg.syncPassword) return '';
  const authRes = await httpsRequest(
    `https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=${cfg.webApiKey}`,
    'POST',
    { 'Content-Type': 'application/json' },
    JSON.stringify({ email: cfg.syncEmail, password: cfg.syncPassword, returnSecureToken: true })
  );
  if (authRes.status < 200 || authRes.status >= 300) {
    throw new Error(`Firebase Auth lỗi (${authRes.status})`);
  }
  const parsed = JSON.parse(authRes.body);
  cachedIdToken = parsed.idToken || '';
  cachedTokenExp = Date.now() + 45 * 60 * 1000;
  return cachedIdToken;
}

async function patchSyncRequestStatus(cfg, token, requestedAt, mode, status, handledAt) {
  const shopDocId = cfg.shopDocId || 'CPS-HCM-Q09-125LVV';
  const payload = JSON.stringify({
    fields: {
      requestedAt: { integerValue: String(requestedAt) },
      mode: { stringValue: mode },
      status: { stringValue: status },
      handledAt: { integerValue: String(handledAt) }
    }
  });
  await httpsRequest(
    `https://firestore.googleapis.com/v1/projects/${cfg.projectId}/databases/(default)/documents/sync_requests/${shopDocId}`,
    'PATCH',
    { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` },
    payload
  );
}

let lastHandledRemoteAt = 0;
async function pollRemoteSyncRequests() {
  if (sepBusy) return;
  try {
    const cfg = readJsonSafe(FB_CONFIG_PATH, null);
    if (!cfg || !cfg.projectId || !cfg.webApiKey) return;
    const shopDocId = cfg.shopDocId || 'CPS-HCM-Q09-125LVV';
    const token = await getFirebaseToken(cfg);
    if (!token) return;
    const res = await httpsRequest(
      `https://firestore.googleapis.com/v1/projects/${cfg.projectId}/databases/(default)/documents/sync_requests/${shopDocId}`,
      'GET',
      { Authorization: `Bearer ${token}` },
      null
    );
    if (res.status !== 200) return;
    const fields = (JSON.parse(res.body).fields) || {};
    const status = fields.status?.stringValue || '';
    const mode = fields.mode?.stringValue || 'SYNC_SEP';
    const requestedAt = Number(fields.requestedAt?.integerValue || '0');
    if (status !== 'PENDING' || requestedAt <= lastHandledRemoteAt) return;

    sepBusy = true;
    lastHandledRemoteAt = requestedAt;
    console.log(`[REMOTE_SYNC] Picked up ${mode} requestedAt=${requestedAt}`);
    try {
      await patchSyncRequestStatus(cfg, token, requestedAt, mode, 'RUNNING', 0);
      const refreshScript = path.join(ANALYZER_DIR, 'sep_refresh_warranty.ps1');
      const analyzeScript = path.join(ANALYZER_DIR, 'sync_app_sep.ps1');
      if (mode === 'CHECK_STOCK') {
        await runPowerShell(refreshScript, ['-MonthsBack', '12', '-ClearSoAndImei']);
        await runPowerShell(analyzeScript, ['-ShiftLabel', 'REMOTE KHO', '-CheckStock']);
      } else if (mode === 'RUN_WORK_CHECK') {
        const workScript = path.join(ANALYZER_DIR, 'run_manual_work_check.ps1');
        await runPowerShell(workScript, ['-ShiftLabel', 'REMOTE KT CV']);
      } else if (mode === 'RUN_COURSES_CHECK') {
        const courseScript = path.join(ANALYZER_DIR, 'run_manual_courses_check.ps1');
        await runPowerShell(courseScript, []);
      } else {
        await runPowerShell(refreshScript, ['-MonthsBack', '12', '-ClearSoAndImei']);
        await runPowerShell(analyzeScript, ['-ShiftLabel', 'REMOTE APP']);
      }
      const orders = readJsonSafe(ORDERS_PATH, []);
      const now = new Date();
      const updatedAt = `${now.getFullYear()}-${String(now.getMonth() + 1).padStart(2, '0')}-${String(now.getDate()).padStart(2, '0')} ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;
      writeJsonSafe(META_PATH, { updatedAt, shiftLabel: mode === 'CHECK_STOCK' ? 'REMOTE KHO' : 'REMOTE APP', count: orders.length });
      await patchSyncRequestStatus(cfg, token, requestedAt, mode, 'DONE', Date.now());
      console.log(`[REMOTE_SYNC] Completed ${mode} (${orders.length} orders)`);
    } catch (err) {
      console.error(`[REMOTE_SYNC] Error: ${err.message}`);
      try { await patchSyncRequestStatus(cfg, token, requestedAt, mode, 'ERROR', Date.now()); } catch {}
    } finally {
      sepBusy = false;
    }
  } catch {}
}

server.listen(PORT, '127.0.0.1', () => {
  console.log(`SEP_PC_APP_READY http://127.0.0.1:${PORT}`);
  setInterval(pollRemoteSyncRequests, 8000);
});

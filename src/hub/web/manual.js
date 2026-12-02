// Drive by Hand: the hub's manual control panel (docs/design/Hub-Manual-Control.md).
// Shown only when the hub runs with --manual-control and this browser may drive.
// Uses the console selected in the Consoles grid above. At most one tap is in
// flight at a time: presses while a tap is already in flight are ignored so
// rapid mashing never queues up taps after you stop pressing.

const MANUAL_HEADERS = { 'Content-Type': 'application/json', 'X-GamePilot-Control': '1' };
const MANUAL_LOG_MAX = 50;
const MANUAL_FLASH_MS = 400;
const MANUAL_STREAM_WIDTH = 640;

// Keyboard key (KeyboardEvent.code, the key's place, whatever the layout) to button.
const MANUAL_KEYMAP = [
  { code: 'ArrowUp', key: '↑', button: 'Up', label: '▲', area: 'd-up' },
  { code: 'ArrowDown', key: '↓', button: 'Down', label: '▼', area: 'd-down' },
  { code: 'ArrowLeft', key: '←', button: 'Left', label: '◀', area: 'd-left' },
  { code: 'ArrowRight', key: '→', button: 'Right', label: '▶', area: 'd-right' },
  { code: 'KeyX', key: 'X', button: 'A', label: 'A', area: 'f-a' },
  { code: 'KeyZ', key: 'Z', button: 'B', label: 'B', area: 'f-b' },
  { code: 'KeyS', key: 'S', button: 'X', label: 'X', area: 'f-x' },
  { code: 'KeyA', key: 'A', button: 'Y', label: 'Y', area: 'f-y' },
  { code: 'KeyQ', key: 'Q', button: 'L', label: 'L', area: 'sh-l' },
  { code: 'KeyW', key: 'W', button: 'R', label: 'R', area: 'sh-r' },
  { code: 'Digit1', key: '1', button: 'ZL', label: 'ZL', area: 'sh-zl' },
  { code: 'Digit2', key: '2', button: 'ZR', label: 'ZR', area: 'sh-zr' },
  { code: 'Backspace', key: 'Bksp', button: 'Select', label: '−', area: 'c-sel' },
  { code: 'KeyH', key: 'H', button: 'Home', label: '⌂', area: 'c-home' },
  { code: 'Enter', key: 'Enter', button: 'Start', label: '+', area: 'c-start' },
];

const manual = {
  allowed: false,
  console: null, // the console driven now, or null
  state: null, // 'starting' | 'driving' | 'leaving'
  watchPort: null,
  sending: false,
  log: [],
};

function manualEl(id) {
  return document.getElementById(id);
}

function manualEntry(code) {
  return MANUAL_KEYMAP.find((k) => k.code === code) || null;
}

function manualCap(code) {
  return manualEl('manualKey-' + code);
}

function selectedManualTarget() {
  if (typeof selectedConsole === 'undefined' || !selectedConsole) return null;
  const list = typeof consoles !== 'undefined' ? consoles : [];
  return list.find((c) => c.id === selectedConsole) || { id: selectedConsole, name: selectedConsole };
}

function keyBtn(code, extraClass) {
  const k = manualEntry(code);
  return (
    `<button type="button" class="keycap ${extraClass || ''}" ` +
    `id="manualKey-${esc(k.code)}" data-code="${esc(k.code)}" ` +
    `title="${esc(k.button)} (key: ${esc(k.key)})">` +
    `<span class="btn-face">${esc(k.label)}</span>` +
    `<span class="btn-key">${esc(k.key)}</span></button>`
  );
}

function renderManualKeys() {
  const host = manualEl('manualKeys');
  host.innerHTML =
    `<div class="gp-shoulders">` +
      `<div class="gp-sh-left">${keyBtn('Digit1', 'gp-trig')}${keyBtn('KeyQ', 'gp-bump')}</div>` +
      `<div class="gp-sh-right">${keyBtn('KeyW', 'gp-bump')}${keyBtn('Digit2', 'gp-trig')}</div>` +
    `</div>` +
    `<div class="gp-body">` +
      `<div class="gp-dpad">` +
        `<span class="gp-empty"></span>${keyBtn('ArrowUp', 'gp-dir')}<span class="gp-empty"></span>` +
        `${keyBtn('ArrowLeft', 'gp-dir')}<span class="gp-center"></span>${keyBtn('ArrowRight', 'gp-dir')}` +
        `<span class="gp-empty"></span>${keyBtn('ArrowDown', 'gp-dir')}<span class="gp-empty"></span>` +
      `</div>` +
      `<div class="gp-sys">` +
        `${keyBtn('Backspace', 'gp-pill')}` +
        `${keyBtn('KeyH', 'gp-home')}` +
        `${keyBtn('Enter', 'gp-pill')}` +
      `</div>` +
      `<div class="gp-face">` +
        `<span class="gp-empty"></span>${keyBtn('KeyS', 'gp-round')}<span class="gp-empty"></span>` +
        `${keyBtn('KeyA', 'gp-round')}<span class="gp-empty"></span>${keyBtn('KeyX', 'gp-round')}` +
        `<span class="gp-empty"></span>${keyBtn('KeyZ', 'gp-round')}<span class="gp-empty"></span>` +
      `</div>` +
    `</div>`;
}

function renderManualLog() {
  manualEl('manualLog').innerHTML = manual.log
    .map((l) => `<li class="${l.ok ? 'ok' : 'refused'}">${esc(l.text)}</li>`)
    .join('');
}

function manualLogLine(ok, text) {
  manual.log.unshift({ ok, text });
  if (manual.log.length > MANUAL_LOG_MAX) manual.log.length = MANUAL_LOG_MAX;
  renderManualLog();
}

function flashCap(code, cls) {
  const cap = manualCap(code);
  if (!cap) return;
  cap.classList.toggle(cls, true);
  setTimeout(() => cap.classList.toggle(cls, false), MANUAL_FLASH_MS);
}

function renderManualState() {
  const driving = manual.state === 'driving';
  const target = selectedManualTarget();
  manualEl('manualState').textContent = manual.console
    ? `${manual.console}: ${manual.state}`
    : target
      ? `Target: ${target.name} (${target.id})`
      : 'Select a console above';
  manualEl('manualStart').disabled = !!manual.console || !target;
  manualEl('manualLeave').disabled = !manual.console;
  manualEl('manualBody').classList.toggle('hidden', !manual.console);
  const watchLink = manualEl('manualWatchLink');
  if (watchLink) {
    const watchUrl =
      driving && manual.watchPort
        ? `http://${window.location.hostname}:${manual.watchPort}/`
        : '';
    watchLink.classList.toggle('hidden', !watchUrl);
    if (watchUrl) watchLink.href = watchUrl;
  }
  const stream = manualEl('manualStream');
  const src =
    driving && manual.watchPort
      ? `http://${window.location.hostname}:${manual.watchPort}/stream?w=${MANUAL_STREAM_WIDTH}`
      : '';
  stream.classList.toggle('hidden', !src);
  if (stream.dataset.want !== src) {
    stream.dataset.want = src;
    stream.src = src;
  }
}

// A POST to the hub, never throwing: a hub that cannot be reached, or a reply
// that is not JSON, comes back as a refusal with why, so Leave and later taps go on.
async function manualPost(path, body) {
  let r;
  try {
    r = await fetch(path, {
      method: 'POST',
      headers: MANUAL_HEADERS,
      body: body ? JSON.stringify(body) : '',
    });
  } catch (e) {
    return { ok: false, status: 0, json: { error: 'hub unreachable: ' + e.message } };
  }
  try {
    return { ok: r.ok, status: r.status, json: await r.json() };
  } catch (e) {
    return { ok: false, status: r.status, json: { error: 'hub answered ' + r.status + ', not JSON' } };
  }
}

function manualPath(id, action) {
  return '/api/consoles/' + encodeURIComponent(id) + '/manual/' + action;
}

function applyManualConsole(c) {
  manual.state = c ? c.state : null;
  manual.watchPort = c ? c.watch_port : null;
  if (!c) manual.console = null;
  renderManualState();
}

// The poll of GET /api/manual: a hub that does not answer (restarting, gone)
// leaves the panel as it was until the next poll.
async function loadManual() {
  let j;
  try {
    const r = await fetch('/api/manual');
    if (!r.ok) return;
    j = await r.json();
  } catch (e) {
    return;
  }
  manual.allowed = !!j.allowed;
  manualEl('manualSection').classList.toggle('hidden', !manual.allowed);
  if (!manual.allowed) return;
  if (manual.console) {
    applyManualConsole((j.consoles || []).find((c) => c.console === manual.console));
  } else {
    renderManualState();
  }
}

async function manualStart() {
  const target = selectedManualTarget();
  manualEl('manualErr').textContent = '';
  if (!target) {
    manualEl('manualErr').textContent = 'Select a console above first.';
    return;
  }
  const id = target.id;
  const r = await manualPost(manualPath(id, 'start'));
  if (!r.ok) {
    manualEl('manualErr').textContent = r.json.error || 'could not take ' + id;
    return;
  }
  manual.console = id;
  applyManualConsole(r.json);
}

async function manualLeave() {
  const id = manual.console;
  if (!id) return;
  await manualPost(manualPath(id, 'stop'));
  manual.console = null;
  applyManualConsole(null);
}

async function sendTap(tap) {
  const t0 = Date.now();
  const r = await manualPost(manualPath(manual.console, 'press'), { button: tap.button });
  const ms = Date.now() - t0;
  if (r.ok) {
    flashCap(tap.code, 'ok');
    manualLogLine(true, `${tap.button} · seq ${r.json.seq} · ${ms} ms`);
  } else {
    flashCap(tap.code, 'refused');
    manualLogLine(false, `${tap.button} · ${r.json.error || 'refused (' + r.status + ')'}`);
  }
}

// At most one tap in flight at a time: presses while a tap is already in flight
// are ignored so rapid mashing never queues up taps after you stop pressing.
async function triggerTap(k) {
  if (manual.state !== 'driving' || !manual.console || manual.sending) return false;
  manual.sending = true;
  try {
    await sendTap(k);
  } finally {
    manual.sending = false;
  }
  return true;
}

function typingIn(target) {
  const tag = target && target.tagName ? target.tagName.toUpperCase() : '';
  return tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA';
}

function onManualKeydown(e) {
  if (manual.state !== 'driving') return;
  if (e.ctrlKey || e.altKey || e.metaKey || typingIn(e.target)) return;
  const k = manualEntry(e.code);
  if (!k) return;
  e.preventDefault();
  if (e.repeat || manual.sending) return;
  const cap = manualCap(k.code);
  if (cap) cap.classList.toggle('down', true);
  triggerTap(k);
}

function onManualKeyup(e) {
  const cap = manualCap(e.code);
  if (cap) cap.classList.toggle('down', false);
}

function onManualPadClick(e) {
  const btn = e.target && e.target.closest ? e.target.closest('button[data-code]') : null;
  if (!btn) return;
  const k = manualEntry(btn.dataset.code);
  if (!k || manual.sending) return;
  btn.classList.toggle('down', true);
  triggerTap(k).finally(() => btn.classList.toggle('down', false));
}

// Leaving the page leaves the console (a keepalive request outlives the page).
function onManualPagehide() {
  if (!manual.console) return;
  fetch(manualPath(manual.console, 'stop'), {
    method: 'POST',
    headers: MANUAL_HEADERS,
    keepalive: true,
  });
}

renderManualKeys();
renderManualState();
if (manualEl('manualKeys').addEventListener) {
  manualEl('manualKeys').addEventListener('click', onManualPadClick);
}
document.addEventListener('keydown', onManualKeydown);
document.addEventListener('keyup', onManualKeyup);
window.addEventListener('pagehide', onManualPagehide);
loadManual();
setInterval(loadManual, 2000);

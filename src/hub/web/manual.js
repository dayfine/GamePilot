// Drive by Hand: the hub's manual control panel (docs/design/Hub-Manual-Control.md).
// Shown only when the hub runs with --manual-control and this browser may drive.
// Each mapped keydown is one tap: its key cap lights at once, the tap is queued
// and sent to the hub one at a time, and the log gets a line once the daemon
// has pressed it (or says why it refused).

const MANUAL_HEADERS = { 'Content-Type': 'application/json', 'X-GamePilot-Control': '1' };
const MANUAL_LOG_MAX = 50;
const MANUAL_FLASH_MS = 400;
const MANUAL_STREAM_WIDTH = 640;

// Keyboard key (KeyboardEvent.code, the key's place, whatever the layout) to button.
const MANUAL_KEYMAP = [
  { code: 'ArrowUp', key: '↑', button: 'Up' },
  { code: 'ArrowDown', key: '↓', button: 'Down' },
  { code: 'ArrowLeft', key: '←', button: 'Left' },
  { code: 'ArrowRight', key: '→', button: 'Right' },
  { code: 'KeyX', key: 'X', button: 'A' },
  { code: 'KeyZ', key: 'Z', button: 'B' },
  { code: 'KeyS', key: 'S', button: 'X' },
  { code: 'KeyA', key: 'A', button: 'Y' },
  { code: 'KeyQ', key: 'Q', button: 'L' },
  { code: 'KeyW', key: 'W', button: 'R' },
  { code: 'Digit1', key: '1', button: 'ZL' },
  { code: 'Digit2', key: '2', button: 'ZR' },
  { code: 'Enter', key: 'Enter', button: 'Start' },
  { code: 'Backspace', key: 'Bksp', button: 'Select' },
  { code: 'KeyH', key: 'H', button: 'Home' },
];

const manual = {
  allowed: false,
  console: null, // the console driven now, or null
  state: null, // 'starting' | 'driving' | 'leaving'
  watchPort: null,
  queue: [],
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

function renderManualKeys() {
  manualEl('manualKeys').innerHTML = MANUAL_KEYMAP.map(
    (k) =>
      `<span class="keycap" id="manualKey-${esc(k.code)}"><b>${esc(k.key)}</b> ${esc(k.button)}</span>`
  ).join('');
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
  manualEl('manualState').textContent = manual.console
    ? `${manual.console}: ${manual.state}`
    : 'not driving';
  manualEl('manualStart').disabled = !!manual.console;
  manualEl('manualLeave').disabled = !manual.console;
  manualEl('manualConsole').disabled = !!manual.console;
  manualEl('manualBody').classList.toggle('hidden', !manual.console);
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
// that is not JSON, comes back as a refusal with why, so the tap queue and
// Leave go on.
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
  fillManualConsoles();
  if (manual.console) {
    applyManualConsole((j.consoles || []).find((c) => c.console === manual.console));
  }
}

function fillManualConsoles() {
  const sel = manualEl('manualConsole');
  const ids = (typeof consoles !== 'undefined' ? consoles : []).map((c) => c.id);
  const want = ids.map((id) => `<option value="${esc(id)}">${esc(id)}</option>`).join('');
  if (sel.innerHTML !== want) sel.innerHTML = want;
}

async function manualStart() {
  const id = manualEl('manualConsole').value;
  manualEl('manualErr').textContent = '';
  if (!id) return;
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
  manual.queue = [];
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

// Sends the queued taps one at a time, in the order pressed.
async function pumpTaps() {
  if (manual.sending) return;
  manual.sending = true;
  try {
    while (manual.queue.length && manual.console) {
      await sendTap(manual.queue.shift());
    }
  } finally {
    manual.sending = false;
  }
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
  if (e.repeat) return;
  const cap = manualCap(k.code);
  if (cap) cap.classList.toggle('down', true);
  manual.queue.push(k);
  pumpTaps();
}

function onManualKeyup(e) {
  const cap = manualCap(e.code);
  if (cap) cap.classList.toggle('down', false);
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
document.addEventListener('keydown', onManualKeydown);
document.addEventListener('keyup', onManualKeyup);
window.addEventListener('pagehide', onManualPagehide);
loadManual();
setInterval(loadManual, 2000);

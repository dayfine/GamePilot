// Drive by Hand: the hub's manual control panel (docs/design/Hub-Manual-Control.md).
// Take Control sits on each console's card when the hub runs with
// --manual-control and this browser may drive; it opens the console's watch
// page in a new tab with control held, and this panel shows the console
// being driven. At most one tap is in flight at a time: presses while a tap is
// already in flight are ignored so rapid mashing never queues up taps after
// you stop pressing. Sticks stream: while a stick key is held or a gamepad's
// stick is tilted, the page sends back-to-back 100 ms tilts, the next when the
// previous one answers, and stops when it is let go.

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

// Stick keys: I J K L tilt the left stick (walking) and R D F G the right one
// (the camera). W A S D and the arrows already tap buttons (mGBA's layout).
const MANUAL_STICK_KEYS = [
  { code: 'KeyI', key: 'I', stick: 'left', dx: 0, dy: 1, label: '▲' },
  { code: 'KeyK', key: 'K', stick: 'left', dx: 0, dy: -1, label: '▼' },
  { code: 'KeyJ', key: 'J', stick: 'left', dx: -1, dy: 0, label: '◀' },
  { code: 'KeyL', key: 'L', stick: 'left', dx: 1, dy: 0, label: '▶' },
  { code: 'KeyR', key: 'R', stick: 'right', dx: 0, dy: 1, label: '▲' },
  { code: 'KeyF', key: 'F', stick: 'right', dx: 0, dy: -1, label: '▼' },
  { code: 'KeyD', key: 'D', stick: 'right', dx: -1, dy: 0, label: '◀' },
  { code: 'KeyG', key: 'G', stick: 'right', dx: 1, dy: 0, label: '▶' },
];
const MANUAL_STICK_HOLD_MS = 100;
const MANUAL_DEADZONE = 0.2;
const MANUAL_GAMEPAD_POLL_MS = 50;

// Gamepad API standard-mapping button index to Switch button. Indices 0..3
// are places (bottom, right, left, top), which on a Pro Controller are the
// Switch's B, A, Y, X, so each maps to the button with that label.
const MANUAL_GAMEPAD_BUTTONS = [
  'B', 'A', 'Y', 'X', 'L', 'R', 'ZL', 'ZR', 'Select', 'Start',
  'LStick', 'RStick', 'Up', 'Down', 'Left', 'Right', 'Home',
];

const manual = {
  allowed: false,
  console: null, // the console driven now, or null
  state: null, // 'starting' | 'driving' | 'watching' | 'leaving' | 'failed'
  watchPort: null,
  takes: 0, // how many times this page took a console
  sending: false,
  log: [],
  stickKeys: new Set(), // codes of the stick keys held down
  padTilt: { left: [0, 0], right: [0, 0] }, // the gamepad's sticks, past the deadzone
  padButtons: [], // the gamepad's buttons down at the last poll
  gamepad: undefined, // the gamepad line shown, undefined before the first poll
  streaming: false,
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

function manualStickKey(code) {
  return MANUAL_STICK_KEYS.find((k) => k.code === code) || null;
}

function keyBtn(code, extraClass) {
  const tap = manualEntry(code);
  const stick = manualStickKey(code);
  const k = tap || { ...stick, button: stick.stick + ' stick ' + stick.label };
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
    `</div>` +
    `<div class="gp-sticks">` +
      stickPad('Left stick', 'KeyI', 'KeyJ', 'KeyL', 'KeyK') +
      stickPad('Right stick', 'KeyR', 'KeyD', 'KeyG', 'KeyF') +
    `</div>`;
}

function stickPad(title, up, left, right, down) {
  return (
    `<div class="gp-stick" title="${esc(title)}">` +
      `<span class="gp-empty"></span>${keyBtn(up, 'gp-dir')}<span class="gp-empty"></span>` +
      `${keyBtn(left, 'gp-dir')}<span class="gp-center"></span>${keyBtn(right, 'gp-dir')}` +
      `<span class="gp-empty"></span>${keyBtn(down, 'gp-dir')}<span class="gp-empty"></span>` +
    `</div>`
  );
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
  const shown = manual.allowed && (manual.console || manualEl('manualErr').textContent);
  manualEl('manualSection').classList.toggle('hidden', !shown);
  manualEl('manualState').textContent = manual.console ? `${manual.console}: ${manual.state}` : '';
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
  if (c && c.state === 'failed') manualEl('manualErr').textContent = c.error || 'its session did not start';
  if (!c) manual.console = null;
  renderManualState();
}

// The poll of GET /api/manual: a hub that does not answer (restarting, gone)
// leaves the panel as it was until the next poll. A list asked for before a
// Take Control may not have its console yet, so it is not applied after it.
async function loadManual() {
  const takes = manual.takes;
  let j;
  try {
    const r = await fetch('/api/manual');
    if (!r.ok) return;
    j = await r.json();
  } catch (e) {
    return;
  }
  const was = manual.allowed;
  manual.allowed = !!j.allowed;
  if (was !== manual.allowed) await manualRefreshCards();
  if (manual.allowed && manual.console && manual.takes === takes) {
    applyManualConsole((j.consoles || []).find((c) => c.console === manual.console));
  } else {
    renderManualState();
  }
}

// Redraws the console cards (their View / Take Control buttons); a hub that
// does not answer leaves them until the next poll.
async function manualRefreshCards() {
  if (typeof loadConsoles !== 'function') return;
  try {
    await loadConsoles();
  } catch (e) {
    // the next poll redraws them
  }
}

// The watch page on [port], driving with ?drive=1; ?ui= names this hub's port
// when it is not the watch page's default (47902).
function manualWatchPage(port, drive) {
  const hubPort = window.location.port;
  const ui = hubPort && hubPort !== '47902' ? 'ui=' + hubPort : '';
  const query = [drive ? 'drive=1' : '', ui].filter(Boolean).join('&');
  return `http://${window.location.hostname}:${port}/` + (query ? '?' + query : '');
}

// A new tab, opened while the click is still being handled (a browser blocks
// one opened later); null when it cannot be opened.
function manualOpenTab() {
  if (typeof window.open !== 'function') return null;
  return window.open('', '_blank');
}

const MANUAL_TAB_WAIT_MS = 45000;
const MANUAL_TAB_POLL_MS = 500;

// Sends the tab to console [id]'s watch page once its daemon is up, or closes
// it when the session failed or never came up.
async function manualSendTab(tab, id) {
  const end = Date.now() + MANUAL_TAB_WAIT_MS;
  while (Date.now() < end && manual.console === id) {
    if (manual.state === 'driving' && manual.watchPort) {
      tab.location.href = manualWatchPage(manual.watchPort, true);
      return;
    }
    if (manual.state === 'failed') break;
    await new Promise((r) => setTimeout(r, MANUAL_TAB_POLL_MS));
    await loadManual();
  }
  tab.close();
}

// Take Control of console [id], from its card: the hub takes it (or starts
// its session), and a new tab shows its watch page driving. A view of it from
// this page ends first: the hub stops a view daemon of its own before it
// takes the console.
async function manualStart(id) {
  const tab = manualOpenTab();
  manualEl('manualErr').textContent = '';
  if (typeof view !== 'undefined' && view.console === id) viewForget();
  const r = await manualPost(manualPath(id, 'start'));
  if (!r.ok) {
    if (tab) tab.close();
    manualEl('manualErr').textContent = r.json.error || 'could not take ' + id;
    renderManualState();
    return;
  }
  manual.takes += 1;
  manual.console = id;
  applyManualConsole(r.json);
  await manualRefreshCards();
  if (tab) await manualSendTab(tab, id);
}

async function manualLeave() {
  const id = manual.console;
  if (!id) return;
  await manualPost(manualPath(id, 'stop'));
  manualEl('manualErr').textContent = '';
  manual.console = null;
  applyManualConsole(null);
  await manualRefreshCards();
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

// A stick's tilt now: the gamepad's when it is tilted, else the stick keys
// held (8 directions, full tilt, diagonals scaled to length 1).
function stickTilt(stick) {
  const pad = manual.padTilt[stick];
  if (pad[0] || pad[1]) return pad;
  let x = 0;
  let y = 0;
  for (const code of manual.stickKeys) {
    const k = manualStickKey(code);
    if (k && k.stick === stick) {
      x += k.dx;
      y += k.dy;
    }
  }
  const len = Math.hypot(x, y);
  return len > 1 ? [x / len, y / len] : [x, y];
}

function tilted(stick) {
  const [x, y] = stickTilt(stick);
  return x !== 0 || y !== 0;
}

// In -1..1, two decimals: the hub refuses a tilt past 1.
function tiltValue(v) {
  return Math.round(Math.max(-1, Math.min(1, v)) * 100) / 100;
}

// Sends 100 ms tilts back to back while a stick is tilted, the next once the
// previous one answers; with both sticks tilted, they take turns. One log line
// per stream: its holds and the last seq, or why the daemon refused.
async function streamSticks() {
  if (manual.streaming) return;
  manual.streaming = true;
  const sent = { left: 0, right: 0 };
  let lastSeq = null;
  let turn = 0;
  try {
    while (manual.state === 'driving' && manual.console) {
      const sticks = ['left', 'right'].filter(tilted);
      if (!sticks.length) break;
      const stick = sticks[turn++ % sticks.length];
      const [x, y] = stickTilt(stick);
      const r = await manualPost(manualPath(manual.console, 'stick'), {
        stick, x: tiltValue(x), y: tiltValue(y), hold_ms: MANUAL_STICK_HOLD_MS,
      });
      if (!r.ok) {
        manualLogLine(false, `${stick} stick · ${r.json.error || 'refused (' + r.status + ')'}`);
        manual.stickKeys.clear();
        return;
      }
      sent[stick] += 1;
      lastSeq = r.json.seq;
    }
  } finally {
    manual.streaming = false;
  }
  const held = ['left', 'right'].filter((s) => sent[s]).map((s) => `${s} stick ×${sent[s]}`);
  if (held.length) manualLogLine(true, `${held.join(', ')} · last seq ${lastSeq}`);
}

// The connected gamepad, polled: its sticks past the deadzone stream tilts
// (the Gamepad API's +y is down, the protocol's up), and a button going down
// taps its Switch button. A browser shows a pad only once one of its buttons
// is pressed while the page has focus. Every open page sees the same pad, so
// it drives only while this page has focus: with two consoles driven in two
// tabs, a press reaches only the one in front.
function deadzone(x, y) {
  return Math.hypot(x, y) < MANUAL_DEADZONE ? [0, 0] : [x, -y];
}

// The gamepad line: the pad, and the console it drives now, if any.
function gamepadLine(id, drives) {
  if (!id) return 'No gamepad seen: press a button on the controller to connect it.';
  if (!drives) return 'Gamepad: ' + id;
  return document.hasFocus()
    ? `Gamepad: ${id} → ${drives}`
    : `Gamepad: ${id} (drives ${drives} while this page has focus)`;
}

function pollGamepad() {
  const pads = navigator.getGamepads ? Array.from(navigator.getGamepads()) : [];
  const pad = pads.find((p) => p && p.connected) || null;
  const id = pad ? pad.id : null;
  const drives = manual.state === 'driving' ? manual.console : null;
  const line = gamepadLine(id, drives);
  if (line !== manual.gamepad) {
    manual.gamepad = line;
    manualEl('manualGamepad').textContent = line;
  }
  if (!pad || !drives || !document.hasFocus()) {
    manual.padTilt = { left: [0, 0], right: [0, 0] };
    // Buttons already down count as seen, so focus coming back taps nothing.
    manual.padButtons = pad ? pad.buttons.map((b) => b.pressed) : [];
    return;
  }
  const a = pad.axes;
  manual.padTilt = {
    left: a.length >= 2 ? deadzone(a[0], a[1]) : [0, 0],
    right: a.length >= 4 ? deadzone(a[2], a[3]) : [0, 0],
  };
  if (tilted('left') || tilted('right')) streamSticks();
  const down = pad.buttons.map((b) => b.pressed);
  down.forEach((d, i) => {
    const button = MANUAL_GAMEPAD_BUTTONS[i];
    if (!d || manual.padButtons[i] || !button) return;
    const k = MANUAL_KEYMAP.find((e) => e.button === button) || { code: 'pad-' + button, button };
    triggerTap(k);
  });
  manual.padButtons = down;
}

function typingIn(target) {
  const tag = target && target.tagName ? target.tagName.toUpperCase() : '';
  return tag === 'INPUT' || tag === 'SELECT' || tag === 'TEXTAREA';
}

function onManualKeydown(e) {
  if (manual.state !== 'driving') return;
  if (e.ctrlKey || e.altKey || e.metaKey || typingIn(e.target)) return;
  if (manualStickKey(e.code)) {
    e.preventDefault();
    manual.stickKeys.add(e.code);
    const cap = manualCap(e.code);
    if (cap) cap.classList.toggle('down', true);
    streamSticks();
    return;
  }
  const k = manualEntry(e.code);
  if (!k) return;
  e.preventDefault();
  if (e.repeat || manual.sending) return;
  const cap = manualCap(k.code);
  if (cap) cap.classList.toggle('down', true);
  triggerTap(k);
}

function onManualKeyup(e) {
  manual.stickKeys.delete(e.code);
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
// A key let go outside the page never sends its keyup: stop the sticks.
window.addEventListener('blur', () => {
  for (const code of manual.stickKeys) {
    const cap = manualCap(code);
    if (cap) cap.classList.toggle('down', false);
  }
  manual.stickKeys.clear();
});
if (typeof navigator !== 'undefined' && navigator.getGamepads) {
  setInterval(pollGamepad, MANUAL_GAMEPAD_POLL_MS);
}
window.addEventListener('pagehide', onManualPagehide);
loadManual();
setInterval(loadManual, 2000);

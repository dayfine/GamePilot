// Drive by Hand on the watch page (docs/design/Hub-Manual-Control.md).
// Talks to the OCaml hub (UI, from watch_keepawake.js) for the console whose
// watch page this is (keepAwakeConsole). Shown only when the hub runs with
// --manual-control and allows this browser. At most one tap is in flight at a
// time: presses while a tap is in flight are ignored so rapid mashing never
// queues up taps after you stop pressing. Sticks stream, as on the hub's panel
// (src/hub/web/manual.js): while a stick key is held or a gamepad's stick is
// tilted, back-to-back 100 ms tilts, the next when the previous one answers.
// While the hub drives or keeps a session of its own on this console (left,
// watching), the page tells it every poll that it is open, so the hub keeps
// that session, and this page, up until the page closes.

const MANUAL_HEADERS = {
  "Content-Type": "application/json",
  "X-GamePilot-Control": "1",
};
const MANUAL_FLASH_MS = 400;

const MANUAL_KEYMAP = [
  { code: "ArrowUp", key: "↑", button: "Up", label: "▲" },
  { code: "ArrowDown", key: "↓", button: "Down", label: "▼" },
  { code: "ArrowLeft", key: "←", button: "Left", label: "◀" },
  { code: "ArrowRight", key: "→", button: "Right", label: "▶" },
  { code: "KeyX", key: "X", button: "A", label: "A" },
  { code: "KeyZ", key: "Z", button: "B", label: "B" },
  { code: "KeyS", key: "S", button: "X", label: "X" },
  { code: "KeyA", key: "A", button: "Y", label: "Y" },
  { code: "KeyQ", key: "Q", button: "L", label: "L" },
  { code: "KeyW", key: "W", button: "R", label: "R" },
  { code: "Digit1", key: "1", button: "ZL", label: "ZL" },
  { code: "Digit2", key: "2", button: "ZR", label: "ZR" },
  { code: "Backspace", key: "Bksp", button: "Select", label: "−" },
  { code: "KeyH", key: "H", button: "Home", label: "⌂" },
  { code: "Enter", key: "Enter", button: "Start", label: "+" },
];

// Stick keys: I J K L tilt the left stick (walking) and R D F G the right one
// (the camera). W A S D and the arrows already tap buttons (mGBA's layout).
const MANUAL_STICK_KEYS = [
  { code: "KeyI", key: "I", stick: "left", dx: 0, dy: 1, label: "▲" },
  { code: "KeyK", key: "K", stick: "left", dx: 0, dy: -1, label: "▼" },
  { code: "KeyJ", key: "J", stick: "left", dx: -1, dy: 0, label: "◀" },
  { code: "KeyL", key: "L", stick: "left", dx: 1, dy: 0, label: "▶" },
  { code: "KeyR", key: "R", stick: "right", dx: 0, dy: 1, label: "▲" },
  { code: "KeyF", key: "F", stick: "right", dx: 0, dy: -1, label: "▼" },
  { code: "KeyD", key: "D", stick: "right", dx: -1, dy: 0, label: "◀" },
  { code: "KeyG", key: "G", stick: "right", dx: 1, dy: 0, label: "▶" },
];
const MANUAL_STICK_HOLD_MS = 100;
const MANUAL_DEADZONE = 0.2;
const MANUAL_GAMEPAD_POLL_MS = 50;

// Gamepad API standard-mapping button index to Switch button. Indices 0..3
// are places (bottom, right, left, top), which on a Pro Controller are the
// Switch's B, A, Y, X, so each maps to the button with that label.
const MANUAL_GAMEPAD_BUTTONS = [
  "B", "A", "Y", "X", "L", "R", "ZL", "ZR", "Select", "Start",
  "LStick", "RStick", "Up", "Down", "Left", "Right", "Home",
];

let manualAllowed = false;
let manualStreaming = false;
const manualStickKeys = new Set(); // codes of the stick keys held down
let manualPadTilt = { left: [0, 0], right: [0, 0] }; // past the deadzone
let manualPadButtons = []; // the gamepad's buttons down at the last poll
let manualGamepad; // the gamepad line shown, undefined before the first poll
let manualDriving = false;
let manualSending = false;
let manualWantAutoStart = new URLSearchParams(location.search).get("drive") === "1";

function manualEntry(code) {
  return MANUAL_KEYMAP.find((k) => k.code === code) || null;
}

function manualStickKey(code) {
  return MANUAL_STICK_KEYS.find((k) => k.code === code) || null;
}

function manualBtn(code, extraClass) {
  const stick = manualStickKey(code);
  const k = manualEntry(code) || { ...stick, button: stick.stick + " stick " + stick.label };
  const b = document.createElement("button");
  b.type = "button";
  b.className = "gp-btn " + (extraClass || "");
  b.id = "watch-key-" + k.code;
  b.dataset.code = k.code;
  b.title = k.button + " (key: " + k.key + ")";
  const face = document.createElement("span");
  face.className = "gp-face-lbl";
  face.textContent = k.label;
  const key = document.createElement("span");
  key.className = "gp-key-lbl";
  key.textContent = k.key;
  b.append(face, key);
  return b;
}

function manualEmpty(cls) {
  const s = document.createElement("span");
  s.className = cls || "gp-empty";
  return s;
}

function buildManualPad() {
  const pad = $("manual-pad");
  pad.replaceChildren();
  const bar = document.createElement("div");
  bar.className = "gp-bar";
  bar.textContent = "Drive by Hand — press keys or click buttons (100 ms tap; debounced while in flight). " +
    "I J K L walk (left stick), R D F G turn the camera (right stick), streamed while held.";

  const shoulders = document.createElement("div");
  shoulders.className = "gp-shoulders";
  const shL = document.createElement("div");
  shL.className = "gp-sh-group";
  shL.append(manualBtn("Digit1", "gp-trig"), manualBtn("KeyQ", "gp-bump"));
  const shR = document.createElement("div");
  shR.className = "gp-sh-group";
  shR.append(manualBtn("KeyW", "gp-bump"), manualBtn("Digit2", "gp-trig"));
  shoulders.append(shL, shR);

  const body = document.createElement("div");
  body.className = "gp-body";

  const dpad = document.createElement("div");
  dpad.className = "gp-grid";
  dpad.append(
    manualEmpty(), manualBtn("ArrowUp", "gp-dir"), manualEmpty(),
    manualBtn("ArrowLeft", "gp-dir"), manualEmpty("gp-center"), manualBtn("ArrowRight", "gp-dir"),
    manualEmpty(), manualBtn("ArrowDown", "gp-dir"), manualEmpty()
  );

  const sys = document.createElement("div");
  sys.className = "gp-sys";
  sys.append(
    manualBtn("Backspace", "gp-pill"),
    manualBtn("KeyH", "gp-home"),
    manualBtn("Enter", "gp-pill")
  );

  const face = document.createElement("div");
  face.className = "gp-grid";
  face.append(
    manualEmpty(), manualBtn("KeyS", "gp-round"), manualEmpty(),
    manualBtn("KeyA", "gp-round"), manualEmpty(), manualBtn("KeyX", "gp-round"),
    manualEmpty(), manualBtn("KeyZ", "gp-round"), manualEmpty()
  );

  body.append(dpad, sys, face);

  const sticks = document.createElement("div");
  sticks.className = "gp-sticks";
  sticks.append(
    manualStickPad("Left stick", "KeyI", "KeyJ", "KeyL", "KeyK"),
    manualStickPad("Right stick", "KeyR", "KeyD", "KeyG", "KeyF")
  );

  const gamepad = document.createElement("div");
  gamepad.className = "gp-bar";
  gamepad.id = "manual-gamepad";
  pad.append(bar, shoulders, body, sticks, gamepad);
}

function manualStickPad(title, up, left, right, down) {
  const grid = document.createElement("div");
  grid.className = "gp-grid";
  grid.title = title;
  grid.append(
    manualEmpty(), manualBtn(up, "gp-dir"), manualEmpty(),
    manualBtn(left, "gp-dir"), manualEmpty("gp-center"), manualBtn(right, "gp-dir"),
    manualEmpty(), manualBtn(down, "gp-dir"), manualEmpty()
  );
  return grid;
}

function updateManualUi() {
  const btn = $("manual-drive");
  const pad = $("manual-pad");
  const show = manualAllowed && !!keepAwakeConsole;
  btn.hidden = !show;
  btn.classList.toggle("active", manualDriving);
  btn.textContent = manualDriving ? "Leave Control" : "Drive by Hand";
  pad.hidden = !show || !manualDriving;
}

async function manualRequest(action, body) {
  const url = UI + "api/consoles/" + encodeURIComponent(keepAwakeConsole) + "/manual/" + action;
  try {
    const r = await fetch(url, {
      method: "POST",
      headers: MANUAL_HEADERS,
      body: body ? JSON.stringify(body) : "",
    });
    const json = await r.json().catch(() => ({}));
    return { ok: r.ok, status: r.status, json };
  } catch (e) {
    return { ok: false, status: 0, json: { error: "hub unreachable: " + e.message } };
  }
}

function flashWatchKey(code, cls) {
  const el = $("watch-key-" + code);
  if (!el) return;
  el.classList.add(cls);
  setTimeout(() => el.classList.remove(cls), MANUAL_FLASH_MS);
}

async function sendWatchTap(k) {
  if (!manualDriving || !keepAwakeConsole || manualSending) return;
  manualSending = true;
  const t0 = Date.now();
  try {
    const r = await manualRequest("press", { button: k.button });
    const ms = Date.now() - t0;
    if (r.ok) {
      flashWatchKey(k.code, "ok");
      addLog(`[Drive] ${k.button} · seq ${r.json.seq} · ${ms} ms`);
    } else {
      flashWatchKey(k.code, "bad");
      addLog(`[Drive] ${k.button} refused: ${r.json.error || r.status}`);
    }
  } finally {
    manualSending = false;
  }
}

async function startWatchDrive() {
  if (!keepAwakeConsole) return;
  const btn = $("manual-drive");
  btn.disabled = true;
  try {
    const r = await manualRequest("start");
    if (r.ok) {
      manualDriving = true;
      addLog(`[Drive] took control of ${keepAwakeConsole}`);
    } else {
      addLog(`[Drive] could not take ${keepAwakeConsole}: ${r.json.error || r.status}`);
    }
  } finally {
    btn.disabled = false;
    updateManualUi();
  }
}

async function stopWatchDrive() {
  if (!keepAwakeConsole) return;
  const btn = $("manual-drive");
  btn.disabled = true;
  try {
    await manualRequest("stop");
    manualDriving = false;
    addLog(`[Drive] left control of ${keepAwakeConsole}`);
  } finally {
    btn.disabled = false;
    updateManualUi();
  }
}

async function pollWatchManual() {
  if (!keepAwakeConsole) {
    manualAllowed = false;
    manualDriving = false;
    updateManualUi();
    return;
  }
  try {
    const r = await fetch(UI + "api/manual", { cache: "no-store" });
    if (!r.ok) {
      manualAllowed = false;
      updateManualUi();
      return;
    }
    const j = await r.json();
    manualAllowed = !!j.allowed;
    const entry = (j.consoles || []).find((c) => c.console === keepAwakeConsole);
    if (entry && manualAllowed) manualRequest("watch");
    if (entry && entry.state === "driving") {
      manualDriving = true;
      manualWantAutoStart = false;
    } else if (entry && entry.state === "failed") {
      if (manualDriving) addLog(`[Drive] could not take ${keepAwakeConsole}: ${entry.error}`);
      manualDriving = false;
    } else if (manualDriving && (!entry || entry.state === "watching")) {
      manualDriving = false;
    }
    updateManualUi();
    if (manualAllowed && manualWantAutoStart && !manualDriving) {
      manualWantAutoStart = false;
      startWatchDrive();
    }
  } catch (e) {
    manualAllowed = false;
    updateManualUi();
  }
}

// A stick's tilt now: the gamepad's when it is tilted, else the stick keys
// held (8 directions, full tilt, diagonals scaled to length 1).
function watchStickTilt(stick) {
  const pad = manualPadTilt[stick];
  if (pad[0] || pad[1]) return pad;
  let x = 0;
  let y = 0;
  for (const code of manualStickKeys) {
    const k = manualStickKey(code);
    if (k && k.stick === stick) {
      x += k.dx;
      y += k.dy;
    }
  }
  const len = Math.hypot(x, y);
  return len > 1 ? [x / len, y / len] : [x, y];
}

function watchStickTilted(stick) {
  const [x, y] = watchStickTilt(stick);
  return x !== 0 || y !== 0;
}

// In -1..1, two decimals: the hub refuses a tilt past 1.
function watchTiltValue(v) {
  return Math.round(Math.max(-1, Math.min(1, v)) * 100) / 100;
}

function releaseWatchStickKeys() {
  for (const code of manualStickKeys) {
    const el = $("watch-key-" + code);
    if (el) el.classList.remove("down");
  }
  manualStickKeys.clear();
}

// Sends 100 ms tilts back to back while a stick is tilted, the next once the
// previous one answers; with both sticks tilted, they take turns. One log line
// per stream: its holds and the last seq, or why the hub refused.
async function streamWatchSticks() {
  if (manualStreaming) return;
  manualStreaming = true;
  const sent = { left: 0, right: 0 };
  let lastSeq = null;
  let turn = 0;
  try {
    while (manualDriving && keepAwakeConsole) {
      const sticks = ["left", "right"].filter(watchStickTilted);
      if (!sticks.length) break;
      const stick = sticks[turn++ % sticks.length];
      const [x, y] = watchStickTilt(stick);
      const r = await manualRequest("stick", {
        stick, x: watchTiltValue(x), y: watchTiltValue(y), hold_ms: MANUAL_STICK_HOLD_MS,
      });
      if (!r.ok) {
        addLog(`[Drive] ${stick} stick refused: ${r.json.error || r.status}`);
        releaseWatchStickKeys();
        return;
      }
      sent[stick] += 1;
      lastSeq = r.json.seq;
    }
  } finally {
    manualStreaming = false;
  }
  const held = ["left", "right"].filter((s) => sent[s]).map((s) => `${s} stick ×${sent[s]}`);
  if (held.length) addLog(`[Drive] ${held.join(", ")} · last seq ${lastSeq}`);
}

// The connected gamepad, polled: its sticks past the deadzone stream tilts
// (the Gamepad API's +y is down, the protocol's up), and a button going down
// taps its Switch button. A browser shows a pad only once one of its buttons
// is pressed while the page has focus. Every open page sees the same pad, so
// it drives only while this page has focus: with two consoles driven in two
// tabs, a press reaches only the one in front.
function watchDeadzone(x, y) {
  return Math.hypot(x, y) < MANUAL_DEADZONE ? [0, 0] : [x, -y];
}

// The gamepad line: the pad, and the console it drives now, if any.
function watchGamepadLine(id, drives) {
  if (!id) return "No gamepad seen: press a button on the controller to connect it.";
  if (!drives) return "Gamepad: " + id;
  return document.hasFocus()
    ? `Gamepad: ${id} → ${drives}`
    : `Gamepad: ${id} (drives ${drives} while this page has focus)`;
}

function pollWatchGamepad() {
  const pads = Array.from(navigator.getGamepads());
  const pad = pads.find((p) => p && p.connected) || null;
  const id = pad ? pad.id : null;
  const drives = manualDriving ? keepAwakeConsole : null;
  const line = watchGamepadLine(id, drives);
  if (line !== manualGamepad) {
    manualGamepad = line;
    $("manual-gamepad").textContent = line;
  }
  if (!pad || !drives || !document.hasFocus()) {
    manualPadTilt = { left: [0, 0], right: [0, 0] };
    // Buttons already down count as seen, so focus coming back taps nothing.
    manualPadButtons = pad ? pad.buttons.map((b) => b.pressed) : [];
    return;
  }
  const a = pad.axes;
  manualPadTilt = {
    left: a.length >= 2 ? watchDeadzone(a[0], a[1]) : [0, 0],
    right: a.length >= 4 ? watchDeadzone(a[2], a[3]) : [0, 0],
  };
  if (watchStickTilted("left") || watchStickTilted("right")) streamWatchSticks();
  const down = pad.buttons.map((b) => b.pressed);
  down.forEach((d, i) => {
    const button = MANUAL_GAMEPAD_BUTTONS[i];
    if (!d || manualPadButtons[i] || !button) return;
    const k = MANUAL_KEYMAP.find((e) => e.button === button) || { code: "pad-" + button, button };
    sendWatchTap(k);
  });
  manualPadButtons = down;
}

function typingInField(target) {
  const tag = target && target.tagName ? target.tagName.toUpperCase() : "";
  return tag === "INPUT" || tag === "SELECT" || tag === "TEXTAREA";
}

buildManualPad();

$("manual-drive").addEventListener("click", () => {
  if (manualDriving) stopWatchDrive();
  else startWatchDrive();
});

$("manual-pad").addEventListener("click", (e) => {
  const btn = e.target && e.target.closest ? e.target.closest("button[data-code]") : null;
  if (!btn || manualSending) return;
  const k = manualEntry(btn.dataset.code);
  if (!k) return;
  btn.classList.add("down");
  sendWatchTap(k).finally(() => btn.classList.remove("down"));
});

document.addEventListener("keydown", (e) => {
  if (!manualDriving) return;
  if (e.ctrlKey || e.altKey || e.metaKey || typingInField(e.target)) return;
  if (manualStickKey(e.code)) {
    e.preventDefault();
    manualStickKeys.add(e.code);
    const el = $("watch-key-" + e.code);
    if (el) el.classList.add("down");
    streamWatchSticks();
    return;
  }
  const k = manualEntry(e.code);
  if (!k) return;
  e.preventDefault();
  if (e.repeat || manualSending) return;
  const el = $("watch-key-" + k.code);
  if (el) el.classList.add("down");
  sendWatchTap(k);
});

document.addEventListener("keyup", (e) => {
  manualStickKeys.delete(e.code);
  const el = $("watch-key-" + e.code);
  if (el) el.classList.remove("down");
});

// A key let go outside the page never sends its keyup: stop the sticks.
window.addEventListener("blur", releaseWatchStickKeys);
if (navigator.getGamepads) setInterval(pollWatchGamepad, MANUAL_GAMEPAD_POLL_MS);

setTimeout(pollWatchManual, 500);
setInterval(pollWatchManual, 5000);

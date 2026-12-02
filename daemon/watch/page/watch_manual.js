// Drive by Hand on the watch page (docs/design/Hub-Manual-Control.md).
// Talks to the OCaml hub (UI, from watch_keepawake.js) for the console whose
// watch page this is (keepAwakeConsole). Shown only when the hub runs with
// --manual-control and allows this browser. At most one tap is in flight at a
// time: presses while a tap is in flight are ignored so rapid mashing never
// queues up taps after you stop pressing.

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

let manualAllowed = false;
let manualDriving = false;
let manualSending = false;
let manualWantAutoStart = new URLSearchParams(location.search).get("drive") === "1";

function manualEntry(code) {
  return MANUAL_KEYMAP.find((k) => k.code === code) || null;
}

function manualBtn(code, extraClass) {
  const k = manualEntry(code);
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
  bar.textContent = "Drive by Hand — press keys or click buttons (100 ms tap; debounced while in flight)";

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
  pad.append(bar, shoulders, body);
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
    if (entry && entry.state === "driving") {
      manualDriving = true;
      manualWantAutoStart = false;
    } else if (manualDriving && (!entry || entry.state === "off")) {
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
  const k = manualEntry(e.code);
  if (!k) return;
  e.preventDefault();
  if (e.repeat || manualSending) return;
  const el = $("watch-key-" + k.code);
  if (el) el.classList.add("down");
  sendWatchTap(k);
});

document.addEventListener("keyup", (e) => {
  const el = $("watch-key-" + e.code);
  if (el) el.classList.remove("down");
});

setTimeout(pollWatchManual, 500);
setInterval(pollWatchManual, 5000);

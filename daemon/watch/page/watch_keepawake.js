// The keep-awake toggle (docs/design/Console-Control.md, "Keep-awake"). The
// setting belongs to the console, not to this daemon, so it lives with the
// hub (gamepilot ui, port 47902, or ?ui=N): the page asks it for the console
// whose watch page is on this port, shows the toggle in force, and turns it
// on or off there, for every daemon on the console until the next run. Like
// Stop, it is offered only with the run's token; with no hub answering it
// stays hidden. The console found is the page's with or without the token:
// Drive by Hand (watch_manual.js) uses it, and the hub decides who may drive.

const UI_PORT = Number(new URLSearchParams(location.search).get("ui")) || 47902;
const UI = location.protocol + "//" + location.hostname + ":" + UI_PORT + "/";
let keepAwakeConsole = null;

function hideKeepAwake() {
  keepAwakeConsole = null;
  $("keepawake-state").hidden = true;
  $("keepawake").hidden = true;
}

// The hub's answer: {console, name, keepawake: {on, seconds, key, by} | null}.
function showKeepAwake(reply) {
  keepAwakeConsole = reply.console;
  const k = reply.keepawake;
  const state = $("keepawake-state");
  state.hidden = !TOKEN;
  state.textContent = !k ? "keep-awake: the run's default" :
    k.on ? `keep-awake: on (${k.key} after ${k.seconds} s)` : "keep-awake: off";
  state.title = k ? `set by ${k.by} until the next run` : "";
  const button = $("keepawake");
  button.hidden = !TOKEN;
  button.dataset.on = k && !k.on ? "1" : "0";
  button.textContent = k && !k.on ? "Keep Awake On" : "Keep Awake Off";
}

async function pollKeepAwake() {
  const port = runPort || Number(location.port);
  if (!port) return hideKeepAwake();
  try {
    const response = await fetch(UI + "api/keepawake?watch_port=" + port, {cache: "no-store"});
    if (!response.ok) return hideKeepAwake();
    showKeepAwake(await response.json());
  } catch (e) {
    hideKeepAwake();
  }
}

$("keepawake").addEventListener("click", async () => {
  if (!keepAwakeConsole) return;
  const button = $("keepawake");
  const on = button.dataset.on === "1";
  button.disabled = true;
  try {
    const response = await fetch(UI + "api/consoles/" + encodeURIComponent(keepAwakeConsole) +
                                 "/keepawake?on=" + (on ? "1" : "0"), {method: "POST"});
    const reply = await response.json();
    addLog(response.ok ? `[Watch] keep-awake ${on ? "on" : "off"} until the next run: ${reply.daemon}` :
           "[Watch] keep-awake not changed: " + reply.error);
  } catch (e) {
    addLog("[Watch] keep-awake not changed: no hub on port " + UI_PORT);
  } finally {
    button.disabled = false;
    pollKeepAwake();
  }
});

hideKeepAwake();
pollKeepAwake();
setInterval(pollKeepAwake, 5000);

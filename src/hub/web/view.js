// View: a console's live picture with nothing sent to it (src/hub/lib/console_view.mli).
// The hub opens the watch page of a GamePilot daemon already on the console, or
// starts a view daemon for the window of the app outside GamePilot driving it
// (e.g. Pokémon Automation) or a free Switch's capture card with no controller
// board, and opens its watch page in a new tab. A view the hub started lives
// while this page renews it, and stops cleanly when its watch tab closes.

const VIEW_RENEW_MS = 5000;
const VIEW_TAB_CHECK_MS = 1000;
const VIEW_READY_WAIT_MS = 15000;
const VIEW_READY_POLL_MS = 200;

const view = {
  console: null, // the console viewed now, or null
  info: null, // the hub's answer: source, watch_port, ours, text
  tab: null, // the watch page tab opened by viewStart, or null
  timer: null,
  tabTimer: null,
};

function viewEl(id) {
  return document.getElementById(id);
}

// The watch page on [port]; ?ui= names this hub's port when it is not the
// watch page's default (47902).
function viewWatchPage(port) {
  const hubPort = window.location.port;
  const ui = hubPort && hubPort !== '47902' ? '?ui=' + hubPort : '';
  return `http://${window.location.hostname}:${port}/` + ui;
}

// A new tab, opened while the click is still being handled (a browser blocks
// one opened later); null when it cannot be opened.
function viewOpenTab() {
  if (typeof window.open !== 'function') return null;
  return window.open('', '_blank');
}

function renderView() {
  const on = !!(view.console && view.info);
  const errText = viewEl('viewErr').textContent;
  viewEl('viewSection').classList.toggle('hidden', !view.console && !errText);
  viewEl('viewState').textContent = on
    ? `${view.console}: ${view.info.text}`
    : view.console
      ? `${view.console}: starting watch page...`
      : '';
  const link = viewEl('viewWatchLink');
  link.classList.toggle('hidden', !on);
  if (on) link.href = viewWatchPage(view.info.watch_port);
  const stopBtn = viewEl('viewStop');
  if (stopBtn) stopBtn.classList.toggle('hidden', !view.console);
}

function viewPath(id, action) {
  return '/api/consoles/' + encodeURIComponent(id) + '/view/' + action;
}

// A POST to the hub, never throwing: an unreachable hub or a reply that is not
// JSON comes back as a refusal with why.
async function viewPost(id, action) {
  let r;
  try {
    r = await fetch(viewPath(id, action), { method: 'POST' });
  } catch (e) {
    return { ok: false, json: { error: 'hub unreachable: ' + e.message } };
  }
  try {
    return { ok: r.ok, json: await r.json() };
  } catch (e) {
    return { ok: false, json: { error: 'hub answered ' + r.status + ', not JSON' } };
  }
}

// Redraws the console cards (their View / Take Control buttons); a hub that
// does not answer leaves them until the next poll.
async function viewRefreshCards() {
  if (typeof loadConsoles !== 'function') return;
  try {
    await loadConsoles();
  } catch (e) {
    // the next poll redraws them
  }
}

function viewForget() {
  if (view.timer) clearInterval(view.timer);
  if (view.tabTimer) clearInterval(view.tabTimer);
  if (view.tab && !view.tab.closed) view.tab.close();
  view.console = null;
  view.info = null;
  view.tab = null;
  view.timer = null;
  view.tabTimer = null;
  renderView();
}

// Waits until a view daemon the hub just started accepts HTTP on its watch
// port, so the new tab lands on the watch page instead of connection refused.
async function viewWaitReady(url, tab, id) {
  const end = Date.now() + VIEW_READY_WAIT_MS;
  while (Date.now() < end && view.console === id) {
    if (tab && tab.closed) return false;
    try {
      await fetch(url, { mode: 'no-cors', cache: 'no-store' });
      return true;
    } catch (e) {
      await new Promise((r) => setTimeout(r, VIEW_READY_POLL_MS));
    }
  }
  return view.console === id && !(tab && tab.closed);
}

function viewCheckTab() {
  if (view.console && view.tab && view.tab.closed) viewStop();
}

// The renewal keeps a view the hub started alive; it also follows the source
// when it changes (a run starts on the console, the outside app quits), and
// stops the view once its watch tab is closed.
async function viewRenew() {
  if (!view.console) return;
  if (view.tab && view.tab.closed) {
    await viewStop();
    return;
  }
  const r = await viewPost(view.console, 'start');
  if (!r.ok) {
    viewEl('viewErr').textContent = r.json.error || 'view ended';
    renderView();
    return;
  }
  viewEl('viewErr').textContent = '';
  const prevPort = view.info && view.info.watch_port;
  view.info = r.json;
  if (prevPort && r.json.watch_port !== prevPort && view.tab && !view.tab.closed) {
    view.tab.location.href = viewWatchPage(r.json.watch_port);
  }
  renderView();
}

async function viewStart(id) {
  const tab = viewOpenTab();
  if (view.console && view.console !== id) await viewStop();
  viewEl('viewErr').textContent = '';
  view.console = id;
  view.info = null;
  view.tab = tab;
  renderView();
  const r = await viewPost(id, 'start');
  if (!r.ok) {
    if (tab && !tab.closed) tab.close();
    view.console = null;
    view.info = null;
    view.tab = null;
    viewEl('viewErr').textContent = r.json.error || 'could not view ' + id;
    renderView();
    return;
  }
  view.info = r.json;
  const url = viewWatchPage(r.json.watch_port);
  renderView();
  if (!view.timer) view.timer = setInterval(viewRenew, VIEW_RENEW_MS);
  if (tab && !view.tabTimer) view.tabTimer = setInterval(viewCheckTab, VIEW_TAB_CHECK_MS);
  await viewRefreshCards();
  if (tab) {
    if (r.json.ours) {
      const ready = await viewWaitReady(url, tab, id);
      if (!ready) {
        if (view.console === id && tab.closed) await viewStop();
        return;
      }
    }
    if (view.console === id && !tab.closed) tab.location.href = url;
  }
}

async function viewStop() {
  const id = view.console;
  viewEl('viewErr').textContent = '';
  viewForget();
  if (id) await viewPost(id, 'stop');
  await viewRefreshCards();
}

// Leaving the page stops the view (a keepalive request outlives the page).
function onViewPagehide() {
  if (!view.console) return;
  fetch(viewPath(view.console, 'stop'), { method: 'POST', keepalive: true });
}

renderView();
window.addEventListener('pagehide', onViewPagehide);

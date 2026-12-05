// View: a console's live picture with nothing sent to it (src/hub/lib/console_view.mli).
// The hub shows the watch page of a GamePilot daemon already on the console, or
// the window of the app outside GamePilot driving it (e.g. Pokémon Automation),
// or, on a free Switch, its capture card through a daemon with no controller
// board. A view the hub started lives while this page renews it.

const VIEW_RENEW_MS = 5000;
const VIEW_STREAM_WIDTH = 960;

const view = {
  console: null, // the console viewed now, or null
  info: null, // the hub's answer: source, watch_port, ours, text
  timer: null,
};

function viewEl(id) {
  return document.getElementById(id);
}

function viewBase() {
  return `http://${window.location.hostname}:${view.info.watch_port}`;
}

function renderView() {
  const on = !!(view.console && view.info);
  viewEl('viewSection').classList.toggle('hidden', !view.console);
  viewEl('viewState').textContent = on ? `${view.console}: ${view.info.text}` : view.console || '';
  const link = viewEl('viewWatchLink');
  link.classList.toggle('hidden', !on);
  if (on) link.href = viewBase() + '/';
  const stream = viewEl('viewStream');
  const src = on ? `${viewBase()}/stream?w=${VIEW_STREAM_WIDTH}` : '';
  stream.classList.toggle('hidden', !src);
  if (stream.dataset.want !== src) {
    stream.dataset.want = src;
    stream.src = src;
  }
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
  view.console = null;
  view.info = null;
  view.timer = null;
  renderView();
}

// The renewal keeps a view the hub started alive; it also follows the source
// when it changes (a run starts on the console, the outside app quits).
async function viewRenew() {
  if (!view.console) return;
  const r = await viewPost(view.console, 'start');
  if (!r.ok) {
    viewEl('viewErr').textContent = r.json.error || 'view ended';
    return;
  }
  viewEl('viewErr').textContent = '';
  view.info = r.json;
  renderView();
}

async function viewStart(id) {
  if (view.console && view.console !== id) await viewStop();
  viewEl('viewErr').textContent = '';
  view.console = id;
  renderView();
  const r = await viewPost(id, 'start');
  if (!r.ok) {
    viewEl('viewErr').textContent = r.json.error || 'could not view ' + id;
    view.info = null;
    renderView();
    return;
  }
  view.info = r.json;
  renderView();
  if (!view.timer) view.timer = setInterval(viewRenew, VIEW_RENEW_MS);
  await viewRefreshCards();
}

async function viewStop() {
  const id = view.console;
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

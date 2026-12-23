// The queue cards among the active and recent runs (docs/design/Queue-Runner.md,
// "The hub's queue card"). app.js's loadRuns places them and their run cards.

const ENDED_QUEUE_CARDS = 8;
const QUEUE_STATES = {
  running: ['running', 'running'],
  finished: ['passed', 'finished'],
  stopped: ['failed', 'stopped'],
  not_running: ['stopped', 'not running'],
};
const QUEUE_ENTRY_STATES = {
  done: ['passed', 'done'],
  running: ['running', 'running now'],
  waiting: ['waiting', 'waiting'],
  out_of_tries: ['stopped', 'out of tries'],
  stopped: ['failed', 'stopped here'],
};
// Each shown card by its queue's run id, kept between polls so that a card a
// person opened or closed stays so.
const queueCards = new Map();

async function fetchQueues() {
  const r = await fetch('/api/queues');
  if (!r.ok) return { queues: [], unreadable: [] };
  const j = await r.json();
  return { queues: j.queues || [], unreadable: j.unreadable || [] };
}

function queueConsoleName(id) {
  const c = consoles.find((x) => x.id === id);
  return c ? c.name : id;
}

function queueFollowUps(e) {
  const steps = e.follow_ups || [];
  if (!steps.length) return '';
  const items = steps.map(
    (f) => `${esc(f.checkpoint)} <span class="queue-step-state">(${esc(QUEUE_ENTRY_STATES[f.state][1])})</span>`
  );
  return `<div class="muted">then ${items.join(' → ')}</div>`;
}

// The live run's link, on the entry that runs it; an entry that another queue
// runs lists that queue's entries instead, and the link is on one of them.
function queueRunning(q, e, inner) {
  if (e.state !== 'running') return { link: '', entries: '' };
  if (inner) return { link: '', entries: queueEntries(inner, null) };
  const link = q.series_id
    ? ` <a href="${esc(watchHubBase() + '/series/' + encodeURIComponent(q.series_id) + '/')}" target="_blank">Open live run</a>`
    : '';
  return { link, entries: '' };
}

function queueEntry(q, e, inner) {
  const [pill, label] = QUEUE_ENTRY_STATES[e.state];
  const { link, entries } = queueRunning(q, e, inner);
  return `<li class="queue-entry ${esc(e.state)}">
    <span class="pill ${pill}">${label}</span>
    <div class="queue-what">
      <strong>${esc(e.title)}</strong>${link}
      <div class="muted">${esc(e.checkpoint)} · ${esc(e.program)}</div>
      ${queueFollowUps(e)}
    </div>
    <span class="queue-tries muted">${e.tries} of ${e.budget} ${e.budget === 1 ? 'try' : 'tries'}</span>
    ${entries}
  </li>`;
}

function queueEntries(q, inner) {
  return `<ol class="queue-entries">${(q.entries || []).map((e) => queueEntry(q, e, inner)).join('')}</ol>`;
}

function queueSummary(q) {
  const [pill, label] = QUEUE_STATES[q.state];
  const entries = q.entries || [];
  const done = entries.filter((e) => e.state === 'done').length;
  const spent = entries.filter((e) => e.state === 'out_of_tries').length;
  const where = q.console ? `on ${queueConsoleName(q.console)} · ` : '';
  const progress =
    `${where}${done} of ${entries.length} done` +
    (spent ? `, ${spent} out of tries` : '') +
    ` · saved ${new Date(q.saved_ms).toLocaleString()}`;
  return `<div class="card-top">
      <div><strong>${esc(q.title)}</strong> <span class="muted">(${esc(q.run_id)})</span></div>
      <span class="pill ${pill}">${label}</span>
    </div>
    <div class="muted">${esc(progress)}</div>
    ${q.reason ? `<div class="queue-reason">Stopped: ${esc(q.reason)}</div>` : ''}`;
}

function createQueueCard() {
  const card = document.createElement('details');
  card.className = 'run-item queue-card';
  const part = (tag) => {
    const el = document.createElement(tag);
    card.appendChild(el);
    return { el, html: '' };
  };
  return { card, summary: part('summary'), entries: part('div'), runSlot: part('div').el, state: '' };
}

// Left alone when nothing changed, so a poll does not drop a text selection.
function setPartHtml(part, html) {
  if (part.html === html) return;
  part.html = html;
  part.el.innerHTML = html;
}

// The queue's card: open while it runs, folded once it ends.
function updateQueueCard(q, inner) {
  let entry = queueCards.get(q.run_id);
  if (!entry) {
    entry = createQueueCard();
    queueCards.set(q.run_id, entry);
  }
  if (entry.state !== q.state) {
    entry.state = q.state;
    entry.card.open = q.state === 'running';
  }
  setPartHtml(entry.summary, queueSummary(q));
  setPartHtml(entry.entries, queueEntries(q, inner));
  return entry;
}

function unreadableQueuesNote(unreadable) {
  const note = document.createElement('div');
  note.className = 'muted queue-unreadable';
  note.innerHTML = unreadable
    .slice(0, ENDED_QUEUE_CARDS)
    .map((u) => `Unreadable queue: ${esc(u.run_id)} (${esc(u.error)})`)
    .join('<br>');
  return note;
}

// The cards of the running and of the last ended queues. A queue that another
// one runs has no card of its own: its entries are in the other's.
function updateQueueCards({ queues, unreadable }) {
  const byId = new Map(queues.map((q) => [q.run_id, q]));
  const innerIds = new Set(queues.map((q) => q.inner_run_id).filter(Boolean));
  const own = queues.filter((q) => !innerIds.has(q.run_id));
  const running = own.filter((q) => q.state === 'running');
  const ended = own.filter((q) => q.state !== 'running').slice(0, ENDED_QUEUE_CARDS);
  const shown = new Set([...running, ...ended].map((q) => q.run_id));
  for (const id of queueCards.keys()) if (!shown.has(id)) queueCards.delete(id);
  const card = (q) => updateQueueCard(q, byId.get(q.inner_run_id) || null);
  return {
    running: running.map((q) => ({ ...card(q), runFolder: q.run_folder })),
    ended: ended
      .map((q) => card(q).card)
      .concat(unreadable.length ? [unreadableQueuesNote(unreadable)] : []),
  };
}

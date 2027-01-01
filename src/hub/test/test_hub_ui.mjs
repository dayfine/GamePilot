#!/usr/bin/env node
// Optional dev/CI JS tests for the GamePilot Control Hub web frontend
// (src/hub/web/index.html + src/hub/web/app.js) using Node's built-in
// node:test and vm (zero npm packages). Node is NOT a build or runtime
// dependency of gamepilot itself; CI runs this on Linux where Node is
// preinstalled.
//
// Run: node --test src/hub/test/test_hub_ui.mjs

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';

const webDir = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  '../web'
);

function loadWebAssets() {
  const html = fs.readFileSync(path.join(webDir, 'index.html'), 'utf8');
  const script = ['queues.js', 'app.js']
    .map((name) => fs.readFileSync(path.join(webDir, name), 'utf8'))
    .join('\n');
  const css = fs.readFileSync(path.join(webDir, 'style.css'), 'utf8');
  return { html, script, css };
}

function makeFakeElement(id = '', tagName = 'DIV') {
  const classes = new Set();
  const childNodes = [];
  let _innerHTML = '';
  const el = {
    id,
    tagName: tagName.toUpperCase(),
    textContent: '',
    value: '',
    href: '',
    target: '',
    checked: false,
    disabled: false,
    dataset: {},
    parentNode: null,
    scrollTop: 0,
    clientHeight: 200,
    scrollHeight: 200,
    childNodes,
    get children() {
      return childNodes.filter((n) => n.nodeType !== 3);
    },
    get firstChild() {
      return childNodes[0] || null;
    },
    get className() {
      return Array.from(classes).join(' ');
    },
    set className(val) {
      classes.clear();
      for (const c of String(val || '').split(/\s+/)) {
        if (c) classes.add(c);
      }
    },
    get innerHTML() {
      return _innerHTML;
    },
    set innerHTML(val) {
      _innerHTML = val;
      for (const c of childNodes) c.parentNode = null;
      childNodes.length = 0;
    },
    appendChild(child) {
      if (child.parentNode) child.parentNode.removeChild(child);
      child.parentNode = el;
      childNodes.push(child);
      return child;
    },
    insertBefore(child, ref) {
      if (child.parentNode) child.parentNode.removeChild(child);
      child.parentNode = el;
      const idx = ref ? childNodes.indexOf(ref) : -1;
      if (idx === -1) childNodes.push(child);
      else childNodes.splice(idx, 0, child);
      return child;
    },
    removeChild(child) {
      const idx = childNodes.indexOf(child);
      if (idx !== -1) childNodes.splice(idx, 1);
      child.parentNode = null;
      return child;
    },
    remove() {
      if (el.parentNode) el.parentNode.removeChild(el);
    },
    contains(node) {
      let cur = node;
      while (cur) {
        if (cur === el) return true;
        cur = cur.parentNode;
      }
      return false;
    },
    classList: {
      toggle(c, force) {
        if (force === undefined) {
          if (classes.has(c)) classes.delete(c);
          else classes.add(c);
        } else if (force) {
          classes.add(c);
        } else {
          classes.delete(c);
        }
      },
      contains(c) {
        return classes.has(c);
      },
    },
  };
  return el;
}

function findDescendants(root, pred) {
  const out = [];
  for (const child of root.childNodes || []) {
    if (pred(child)) out.push(child);
    out.push(...findDescendants(child, pred));
  }
  return out;
}

function createHubSandbox(mockRoutes, opts = {}) {
  const { html, script } = loadWebAssets();
  const ids = [
    'cfgPath',
    'liveRunLink',
    'diskBanner',
    'addSection',
    'addId',
    'addName',
    'addBackend',
    'addCapture',
    'addSerial',
    'addPort',
    'lblCapture',
    'lblSerial',
    'lblPort',
    'addErr',
    'captureList',
    'serialList',
    'consoleCount',
    'consolesGrid',
    'selectedConsoleLabel',
    'progSelect',
    'fromSelect',
    'toSelect',
    'modeSelect',
    'progDesc',
    'optsGrid',
    'launchErr',
    'runCount',
    'runsList',
    'historyDir',
    'historyList',
    'historyGame',
    'historyProgram',
    'historyBackend',
    'historyMode',
    'historyResult',
    'historySince',
    'historyUntil',
    'historySearch',
    'historyGroup',
    'historyClear',
    'historyCount',
    'historyPager',
    'historyPageInfo',
    'historyPrev',
    'historyNext',
  ];
  const els = Object.fromEntries(ids.map((id) => [id, makeFakeElement(id)]));
  els.diskBanner.classList.toggle('hidden', true);
  els.addSection.classList.toggle('hidden', true);
  els.modeSelect.value = 'default';
  els.addBackend.value = 'switch';

  const optInputs = [];
  const fetchLog = [];
  const replacedUrls = [];

  const document = {
    getElementById(id) {
      assert.ok(els[id], `unexpected getElementById(${id})`);
      return els[id];
    },
    createElement(tag) {
      return makeFakeElement('', tag);
    },
    createTextNode(text) {
      return { nodeType: 3, textContent: String(text), parentNode: null };
    },
    querySelectorAll(sel) {
      if (sel === '[data-opt]') return optInputs;
      return [];
    },
    // The hub's page carries its person token in a meta tag ([opts.person]).
    querySelector(sel) {
      if (sel === 'meta[name="gamepilot-person"]' && opts.person) {
        return { getAttribute: (name) => (name === 'content' ? opts.person : null) };
      }
      return null;
    },
  };

  let activeSelection = { isCollapsed: true, rangeCount: 0, anchorNode: null, focusNode: null };

  async function fetch(url, init = {}) {
    const method = (init.method || 'GET').toUpperCase();
    const body = init.body ? JSON.parse(init.body) : null;
    fetchLog.push({ method, url, body, headers: init.headers || {} });
    const handler = mockRoutes[`${method} ${url}`];
    assert.ok(handler, `unmocked fetch: ${method} ${url}`);
    const res = typeof handler === 'function' ? handler(body) : handler;
    return {
      ok: (res.status || 200) >= 200 && (res.status || 200) < 300,
      status: res.status || 200,
      async json() {
        return res.json;
      },
    };
  }

  const sandbox = {
    document,
    window: {
      location: {
        hostname: 'Mac-mini.local',
        pathname: '/',
        search: opts.search || '',
      },
      history: {
        replaceState(_s, _t, url) {
          replacedUrls.push(url);
        },
      },
      getSelection() {
        return activeSelection;
      },
    },
    URLSearchParams,
    fetch,
    setInterval: () => 0,
    encodeURIComponent,
    parseInt,
    console,
  };
  vm.createContext(sandbox);
  vm.runInContext(script, sandbox);
  return {
    html,
    sandbox,
    els,
    optInputs,
    fetchLog,
    replacedUrls,
    setSelection(sel) {
      activeSelection = sel;
    },
  };
}

const sampleFixtures = () => ({
  'GET /api/consoles': {
    json: {
      config_path: '/tmp/consoles.json',
      consoles: [
        {
          id: 'console-a',
          name: 'Console A',
          backend: 'switch',
          ready: true,
          status: 'running',
          detail: 'serial /dev/cu.usbmodemA, capture 0',
          active_run: {
            id: 'ext-80610',
            program: 'bdsp.underground',
            external: true,
            pid: 80610,
            watch_url: 'http://127.0.0.1:57023/',
          },
        },
        {
          id: 'console-b',
          name: 'Console B',
          backend: 'switch',
          ready: true,
          status: 'ready',
          detail: 'serial /dev/cu.usbmodemB, capture 1',
          active_run: null,
          claim: { state: 'free' },
        },
      ],
    },
  },
  'GET /api/programs': {
    json: {
      programs: [
        {
          id: 'frlg.supplies',
          name: 'Supplies',
          game_name: 'Pokemon FireRed / LeafGreen',
          description: 'Stock Retro Mail and Super Repel.',
          backends: ['mgba', 'switch'],
          checkpoints: ['01-mail-and-repels'],
          options: [
            {
              key: 'retro-mail',
              doc: 'Retro Mail count',
              kind: 'int_range',
              min: 0,
              max: 999,
              presence: 'default',
              default: '100',
            },
          ],
        },
      ],
    },
  },
  'GET /api/runs': {
    json: {
      runs: [
        {
          id: 'ext-80610',
          console: 'console-a',
          program: 'bdsp.underground',
          command: 'gamepilot_daemon ...',
          status: 'running',
          external: true,
          watch_url: 'http://127.0.0.1:57023/',
          logs: [],
        },
      ],
    },
  },
  'GET /api/queues': { json: { queues: [], unreadable: [] } },
  'GET /api/devices': {
    json: {
      serial_ports: ['/dev/cu.usbmodemA', '/dev/cu.usbmodemB'],
      capture_devices: [{ index: '0', device_id: '0x1100', name: 'USB Video' }],
    },
  },
  'GET /api/history': {
    json: {
      runs_dir: '/tmp/runs',
      watch_hub_port: 47901,
      entries: [
        {
          run: '2026-11-26-bdsp.underground-run-15',
          kind: 'checkpoints',
          game: 'bdsp',
          game_name: 'Pokemon BDSP',
          program: 'bdsp.underground',
          program_name: 'Underground',
          group: 'Farming',
          checkpoint: 'bdsp.underground',
          from: 'bdsp.underground',
          to: 'bdsp.underground',
          backend: 'switch',
          mode: 'run',
          result: 'pass',
          at: '',
          reason: '',
          started_ms: 1795700000000,
          ended_ms: 1795700125000,
          recorded: true,
        },
        {
          run: '2026-11-25-su-01-testing-3',
          kind: 'checkpoints',
          game: 'frlg',
          game_name: 'Pokemon FireRed / LeafGreen',
          program: 'frlg.supplies',
          program_name: 'Supplies',
          group: 'Farming',
          checkpoint: '01-mail-and-repels',
          from: '01-mail-and-repels',
          to: '02-battle-medicine',
          backend: 'mgba',
          mode: 'testing',
          result: 'fail',
          at: '#4 mart',
          reason: 'menu cursor timed out',
          started_ms: 1795600000000,
          ended_ms: 1795600060000,
          recorded: false,
        },
      ],
    },
  },
});

test('Hub HTML offers default/verification modes, Newest Live Run link, and no inline view stream', () => {
  const { html } = loadWebAssets();
  assert.match(html, /<option value="default" selected>default<\/option>/);
  assert.match(html, /<option value="verification">verification<\/option>/);
  assert.match(html, /id="liveRunLink"/);
  assert.match(html, /Newest Live Run/);
  assert.match(html, /<link rel="stylesheet" href="\/style\.css">/);
  assert.match(html, /<script src="\/app\.js"><\/script>/);
  assert.doesNotMatch(html, /id="viewStream"/);
});

test('Program selector groups programs by game in sorted optgroups', async () => {
  const routes = sampleFixtures();
  routes['GET /api/programs'] = {
    json: {
      programs: [
        {
          id: 'plza.intro',
          name: 'Intro',
          game_id: 'plza',
          game_name: 'Pokémon Legends: Z-A',
          description: 'PLZA intro.',
          backends: ['switch'],
          checkpoints: ['01-intro'],
          options: [],
        },
        {
          id: 'frlg.supplies',
          name: 'Supplies',
          game_id: 'frlg',
          game_name: 'Pokémon FireRed/LeafGreen',
          description: 'Stock supplies.',
          backends: ['mgba', 'switch'],
          checkpoints: ['01-mail'],
          options: [],
        },
        {
          id: 'frlg.badges',
          name: 'Badges',
          game_id: 'frlg',
          game_name: 'Pokémon FireRed/LeafGreen',
          description: 'Earn badges.',
          backends: ['mgba'],
          checkpoints: ['01-brock'],
          options: [],
        },
        {
          id: 'bdsp.underground',
          name: 'Underground',
          game_id: 'bdsp',
          game_name: 'Pokémon Brilliant Diamond / Shining Pearl',
          description: 'Dig underground.',
          backends: ['switch'],
          checkpoints: [],
          options: [],
        },
      ],
    },
  };
  const { sandbox, els } = createHubSandbox(routes);
  await sandbox.loadPrograms();
  const html = els.progSelect.innerHTML;
  assert.equal(
    html,
    '<optgroup label="Pokémon Brilliant Diamond / Shining Pearl">' +
      '<option value="bdsp.underground">Underground (bdsp.underground)</option>' +
      '</optgroup>' +
      '<optgroup label="Pokémon FireRed/LeafGreen">' +
      '<option value="frlg.badges">Badges (frlg.badges)</option>' +
      '<option value="frlg.supplies">Supplies (frlg.supplies)</option>' +
      '</optgroup>' +
      '<optgroup label="Pokémon Legends: Z-A">' +
      '<option value="plza.intro">Intro (plza.intro)</option>' +
      '</optgroup>'
  );
});

test('Sequence selector groups sequences by game in sorted optgroups', async () => {
  const routes = sampleFixtures();
  routes['GET /api/sequences'] = {
    json: {
      catalog: [
        {
          id: 'plza.language_sweep',
          title: 'Language Sweep',
          file: 'src/games/pokemon/plza/sequences/language-sweep.sequence.json',
          game_id: 'plza',
          game_name: 'Pokémon Legends: Z-A',
          steps: ['plza.intro'],
          options: [],
        },
        {
          id: 'bdsp.story_loop',
          title: 'Story Loop',
          file: 'src/games/pokemon/bdsp/sequences/story-loop.sequence.json',
          game_id: 'bdsp',
          game_name: 'Pokémon Brilliant Diamond / Shining Pearl',
          steps: ['bdsp.underground'],
          options: [],
        },
      ],
      sequences: [],
    },
  };
  const { sandbox, els } = createHubSandbox(routes);
  for (const id of ['seqSelect', 'seqCount', 'seqDesc', 'seqOptsGrid', 'seqSummary', 'seqLaunchErr', 'seqRunsList']) {
    els[id] = makeFakeElement(id);
  }
  const seqScript = fs.readFileSync(path.join(webDir, 'sequences.js'), 'utf8');
  vm.runInContext(seqScript, sandbox);
  await sandbox.loadSequences();
  assert.equal(
    els.seqSelect.innerHTML,
    '<optgroup label="Pokémon Brilliant Diamond / Shining Pearl">' +
      '<option value="src/games/pokemon/bdsp/sequences/story-loop.sequence.json">Story Loop (bdsp.story_loop)</option>' +
      '</optgroup>' +
      '<optgroup label="Pokémon Legends: Z-A">' +
      '<option value="src/games/pokemon/plza/sequences/language-sweep.sequence.json">Language Sweep (plza.language_sweep)</option>' +
      '</optgroup>'
  );
});

test('Sequence launch and resume send the page\'s person token', async () => {
  const routes = {
    ...sampleFixtures(),
    'GET /api/sequences': { json: { catalog: [], sequences: [] } },
    'POST /api/sequences': { status: 201, json: {} },
    'POST /api/sequences/s1/resume': { status: 201, json: {} },
  };
  const { sandbox, els, fetchLog } = createHubSandbox(routes, { person: 'f00d' });
  for (const id of ['seqSelect', 'seqCount', 'seqDesc', 'seqOptsGrid', 'seqSummary', 'seqLaunchErr', 'seqRunsList']) {
    els[id] = makeFakeElement(id);
  }
  vm.runInContext(fs.readFileSync(path.join(webDir, 'sequences.js'), 'utf8'), sandbox);
  vm.runInContext("selectedConsole = 'console-b'", sandbox);
  await sandbox.resumeSequence('s1');
  const resume = fetchLog.find((x) => x.method === 'POST' && x.url === '/api/sequences/s1/resume');
  assert.ok(resume, 'expected POST /api/sequences/s1/resume');
  assert.equal(resume.headers['X-Gamepilot-Person'], 'f00d');
});

const queueEntryFixture = (id, state, more = {}) => ({
  id,
  title: `Catch ${id}`,
  program: 'frlg.dex_collection',
  checkpoint: `05-${id}`,
  state,
  tries: 0,
  budget: 8,
  follow_ups: [],
  ...more,
});

const queueFixture = (run_id, state, more = {}) => ({
  run_id,
  queue_id: 'dex',
  title: `Queue ${run_id}`,
  state,
  reason: null,
  console: null,
  series_id: null,
  run_folder: null,
  inner_run_id: null,
  saved_ms: 1798001446412,
  entries: [queueEntryFixture('seel', 'done')],
  ...more,
});

const externalRun = (id, run_folder) => ({
  id,
  run_folder,
  console: 'console-b',
  program: 'daemon',
  command: 'gamepilot_daemon ...',
  status: 'running',
  external: true,
  watch_url: null,
  logs: [],
});

// The page with these queues and runs, both of which a test may change.
async function queuePage(queues, { unreadable = [], runs = [] } = {}) {
  const state = { queues, runs, unreadable };
  const { sandbox, els } = createHubSandbox({
    ...sampleFixtures(),
    'GET /api/runs': () => ({ json: { runs: state.runs } }),
    'GET /api/queues': () => ({ json: { queues: state.queues, unreadable: state.unreadable } }),
  });
  await sandbox.loadConsoles();
  await sandbox.loadRuns();
  return { state, sandbox, els, cards: () => els.runsList.children };
}

const cardHtml = (card) => card.children.map((part) => part.innerHTML).join('');
const runIdsIn = (el) => findDescendants(el, (n) => n.dataset && n.dataset.runId).map((n) => n.dataset.runId);
// A top-level card: its run's id, or its queue's title.
const cardName = (card) => card.dataset.runId || cardHtml(card).match(/<strong>(.*?)<\/strong>/)[1];

test('A running queue card lists its entries in order and links the current one to its live run', async () => {
  const page = await queuePage([
    queueFixture('r1', 'running', {
      console: 'console-b',
      series_id: 'r1-3',
      entries: [
        queueEntryFixture('seel', 'done', { tries: 2 }),
        queueEntryFixture('egg', 'running', {
          tries: 3,
          follow_ups: [{ program: 'p', checkpoint: '06-deposit', state: 'waiting' }],
        }),
        queueEntryFixture('ponyta', 'waiting'),
      ],
    }),
  ]);
  const html = cardHtml(page.cards()[0]);
  const rows = html.split('<li').slice(1);
  assert.deepEqual(
    rows.map((r) => r.match(/<strong>(.*?)<\/strong>/)[1]),
    ['Catch seel', 'Catch egg', 'Catch ponyta']
  );
  assert.match(html, /on Console B · 1 of 3 done/);
  assert.match(rows[1], /running now/);
  assert.match(rows[1], /3 of 8 tries/);
  assert.match(rows[1], /06-deposit .*\(waiting\)/);
  assert.match(rows[1], /href="http:\/\/Mac-mini.local:47901\/series\/r1-3\/"/);
  assert.doesNotMatch(rows[0] + rows[2], /href=/);
});

test('Running queues come first, then the other runs, then the ended queues folded', async () => {
  const page = await queuePage(
    [queueFixture('live', 'running', { run_folder: 'live-run' }), queueFixture('old', 'finished')],
    { runs: [externalRun('ext-1', '/runs/other'), externalRun('ext-2', '/runs/live-run')] }
  );
  assert.deepEqual(page.cards().map(cardName), ['Queue live', 'ext-1', 'Queue old']);
  assert.deepEqual(runIdsIn(page.cards()[0]), ['ext-2']);
  assert.deepEqual([page.cards()[0].open, page.cards()[2].open], [true, false]);
  assert.equal(page.els.runCount.textContent, '1 queue(s) running · 2 run(s)');
});

test("A queue's run keeps its card while it runs, and the next run takes its place", async () => {
  const page = await queuePage([queueFixture('live', 'running', { run_folder: 'a' })], {
    runs: [externalRun('ext-1', '/runs/a')],
  });
  const queueCard = page.cards()[0];
  const runCard = findDescendants(queueCard, (n) => n.dataset && n.dataset.runId)[0];
  await page.sandbox.loadRuns();
  assert.equal(findDescendants(queueCard, (n) => n.dataset && n.dataset.runId)[0], runCard);
  page.state.queues = [queueFixture('live', 'running', { run_folder: 'b' })];
  page.state.runs = [externalRun('ext-2', '/runs/b')];
  await page.sandbox.loadRuns();
  assert.deepEqual(page.cards(), [queueCard]);
  assert.deepEqual(runIdsIn(queueCard), ['ext-2']);
});

test('A queue another queue runs is listed inside it, with the live link and the run', async () => {
  const page = await queuePage(
    [
      queueFixture('list', 'running', {
        inner_run_id: 'item',
        series_id: 'item-1',
        run_folder: 'a',
        entries: [queueEntryFixture('scyther', 'running'), queueEntryFixture('next', 'waiting')],
      }),
      queueFixture('item', 'running', {
        series_id: 'item-1',
        run_folder: 'a',
        entries: [queueEntryFixture('coins', 'done'), queueEntryFixture('claim', 'running')],
      }),
    ],
    { runs: [externalRun('ext-1', '/runs/a')] }
  );
  assert.deepEqual(page.cards().map(cardName), ['Queue list']);
  const html = cardHtml(page.cards()[0]);
  assert.deepEqual(
    [...html.matchAll(/<li[\s\S]*?<strong>(.*?)<\/strong>/g)].map((m) => m[1]),
    ['Catch scyther', 'Catch coins', 'Catch claim', 'Catch next']
  );
  assert.equal(html.match(/Open live run/g).length, 1);
  assert.match(html, /Catch claim<\/strong> <a href="[^"]*\/series\/item-1\/"/);
  assert.deepEqual(runIdsIn(page.cards()[0]), ['ext-1']);
});

test('A stopped queue shows its reason, escaped, and a killed one says not running', async () => {
  const page = await queuePage([
    queueFixture('r1', 'stopped', { reason: 'seel: exit 1: <walk>' }),
    queueFixture('r2', 'not_running'),
  ]);
  const [stopped, killed] = page.cards();
  assert.match(stopped.children[0].innerHTML, /Stopped: seel: exit 1: &lt;walk&gt;/);
  assert.match(killed.children[0].innerHTML, /not running/);
  assert.deepEqual([stopped.open, killed.open], [false, false]);
});

test('A card a person closed stays closed at the next poll, and a queue that ends folds', async () => {
  const page = await queuePage([queueFixture('r1', 'running'), queueFixture('r2', 'running')]);
  const [first, second] = page.cards();
  first.open = false;
  await page.sandbox.loadRuns();
  assert.deepEqual([first.open, second.open], [false, true]);
  page.state.queues = [queueFixture('r1', 'running'), queueFixture('r2', 'finished')];
  await page.sandbox.loadRuns();
  assert.deepEqual([first.open, second.open], [false, false]);
});

test("An ended queue drops its run's card once the run is gone", async () => {
  const live = queueFixture('r1', 'running', { run_folder: 'a' });
  const page = await queuePage([live], { runs: [externalRun('ext-1', '/runs/a')] });
  const [card] = page.cards();
  assert.deepEqual(runIdsIn(card), ['ext-1']);
  page.state.queues = [queueFixture('r1', 'stopped')];
  page.state.runs = [];
  await page.sandbox.loadRuns();
  assert.deepEqual(page.cards(), [card]);
  assert.deepEqual(runIdsIn(card), []);
});

test("An ended queue's run that still goes moves out among the other runs", async () => {
  const live = queueFixture('r1', 'running', { run_folder: 'a' });
  const page = await queuePage([live], { runs: [externalRun('ext-1', '/runs/a')] });
  page.state.queues = [queueFixture('r1', 'finished')];
  await page.sandbox.loadRuns();
  assert.deepEqual(page.cards().map(cardName), ['ext-1', 'Queue r1']);
  assert.deepEqual(runIdsIn(page.cards()[1]), []);
});

test('Ended queues are capped, and unreadable folders are one note', async () => {
  const many = Array.from({ length: 12 }, (_, i) => queueFixture(`r${i}`, 'finished'));
  const page = await queuePage(many, { unreadable: [{ run_id: 'bad', error: 'spec.json: <no>' }] });
  assert.equal(page.cards().length, 9);
  assert.match(page.cards()[8].innerHTML, /Unreadable queue: bad \(spec\.json: &lt;no&gt;\)/);
  await page.sandbox.loadRuns();
  assert.equal(page.cards().length, 9);
});

test('With no run and no queue the section says so, and a run then replaces the note', async () => {
  const page = await queuePage([]);
  assert.match(page.els.runsList.innerHTML, /No runs launched yet/);
  page.state.runs = [externalRun('ext-1', '/runs/a')];
  await page.sandbox.loadRuns();
  assert.equal(page.els.runsList.innerHTML, '');
  assert.deepEqual(page.cards().map(cardName), ['ext-1']);
});

test('View opens a watch page tab for hub-started view, includes ?ui= on non-default port, and stops on tab close', async () => {
  const fetchLog = [];
  let readyAttempts = 0;
  const routes = {
    ...sampleFixtures(),
    'POST /api/consoles/console-b/view/start': {
      json: {
        console: 'console-b',
        source: 'capture',
        watch_port: 54321,
        ours: true,
        text: 'capture card 1, no controller board',
      },
    },
    'POST /api/consoles/console-b/view/stop': {
      json: { console: 'console-b', stopped: true },
    },
  };
  const { script } = loadWebAssets();
  const viewScript = fs.readFileSync(path.join(webDir, 'view.js'), 'utf8');
  const els = {};
  const getEl = (id) => (els[id] ||= makeFakeElement(id));
  const tabs = [];
  const sandbox = {
    document: {
      getElementById: getEl,
      createElement: (tag) => makeFakeElement('', tag),
      createTextNode: (text) => ({ nodeType: 3, textContent: String(text), parentNode: null }),
      querySelectorAll: () => [],
    },
    window: {
      location: { hostname: 'Mac-mini.local', port: '48000', pathname: '/', search: '' },
      history: { replaceState() {} },
      getSelection: () => ({ isCollapsed: true, rangeCount: 0 }),
      addEventListener() {},
      open() {
        const tab = { location: { href: '' }, closed: false, close() { this.closed = true; } };
        tabs.push(tab);
        return tab;
      },
    },
    async fetch(url, init = {}) {
      const method = (init.method || 'GET').toUpperCase();
      fetchLog.push({ method, url });
      if (url.startsWith('http://Mac-mini.local:54321/')) {
        readyAttempts += 1;
        if (readyAttempts < 2) throw new TypeError('connection refused');
        return { ok: true, status: 200, async json() { return {}; } };
      }
      const res = routes[`${method} ${url}`];
      assert.ok(res, `unmocked fetch: ${method} ${url}`);
      return {
        ok: (res.status || 200) >= 200 && (res.status || 200) < 300,
        status: res.status || 200,
        async json() { return res.json; },
      };
    },
    URLSearchParams,
    setInterval: () => 0,
    clearInterval: () => {},
    setTimeout: (fn) => fn(),
    encodeURIComponent,
    parseInt,
    console,
  };
  vm.createContext(sandbox);
  vm.runInContext(script, sandbox);
  vm.runInContext(viewScript, sandbox);

  await sandbox.viewStart('console-b');
  assert.equal(readyAttempts, 2, 'should poll until view daemon accepts connections');
  assert.equal(tabs.length, 1);
  assert.equal(tabs[0].location.href, 'http://Mac-mini.local:54321/?ui=48000');
  assert.equal(tabs[0].closed, false);
  assert.equal(getEl('viewWatchLink').href, 'http://Mac-mini.local:54321/?ui=48000');

  // Closing the watch tab triggers viewStop on viewCheckTab.
  tabs[0].closed = true;
  sandbox.viewCheckTab();
  await new Promise((r) => setImmediate(r));
  assert.ok(
    fetchLog.some((x) => x.method === 'POST' && x.url === '/api/consoles/console-b/view/stop'),
    'expected POST /api/consoles/console-b/view/stop when watch tab closes'
  );
  assert.equal(getEl('viewSection').classList.contains('hidden'), true);
});

test('Initial load renders consoles, Newest Live Run link, and full 9-column Run History', async () => {
  const { sandbox, els } = createHubSandbox(sampleFixtures());
  await sandbox.refreshAll();
  assert.equal(els.liveRunLink.href, 'http://Mac-mini.local:47901/live');
  assert.equal(els.consoleCount.textContent, '2 configured');
  assert.match(els.consolesGrid.innerHTML, /Console A/);
  assert.match(els.consolesGrid.innerHTML, /bdsp\.underground/);
  assert.match(els.consolesGrid.innerHTML, /http:\/\/Mac-mini\.local:57023\//);
  assert.match(els.consolesGrid.innerHTML, /Console B/);
  assert.equal(els.runCount.textContent, '1 run(s)');
  const stopBtns = findDescendants(els.runsList, (n) => n.tagName === 'BUTTON');
  assert.equal(stopBtns.length, 1);
  assert.equal(stopBtns[0].classList.contains('hidden'), true);
  assert.equal(els.historyCount.textContent, '2 of 2 runs');
  assert.match(
    els.historyList.innerHTML,
    /http:\/\/Mac-mini\.local:47901\/runs\/2026-11-26-bdsp\.underground-run-15\//
  );
  assert.match(els.historyList.innerHTML, /<span class="tag">frames<\/span>/);
  assert.match(els.historyList.innerHTML, /<b>01-mail-and-repels<\/b> → 02-battle-medicine/);
  assert.match(els.historyList.innerHTML, /failed at #4 mart/);
  assert.match(els.historyList.innerHTML, /menu cursor timed out/);
  assert.match(els.historyList.innerHTML, /Switch/);
  assert.match(els.historyList.innerHTML, /mGBA/);
  assert.match(els.historyList.innerHTML, /2:05/);
});

test('Run History filters, Group by program, Clear, and column sorting work', async () => {
  const { sandbox, els } = createHubSandbox(sampleFixtures());
  await sandbox.refreshAll();

  // Filter by Game
  els.historyGame.value = 'frlg';
  sandbox.onHistoryFilter();
  assert.equal(els.historyCount.textContent, '1 of 2 runs');
  assert.match(els.historyList.innerHTML, /2026-11-25-su-01-testing-3/);
  assert.doesNotMatch(els.historyList.innerHTML, /bdsp\.underground-run-15/);

  // Filter by Backend + Mode + Result + Program + Search
  sandbox.clearHistoryFilters();
  assert.equal(els.historyCount.textContent, '2 of 2 runs');

  els.historyProgram.value = 'bdsp.underground';
  els.historyBackend.value = 'switch';
  els.historyMode.value = 'run';
  els.historyResult.value = 'pass';
  sandbox.onHistoryFilter();
  assert.equal(els.historyCount.textContent, '1 of 2 runs');
  assert.match(els.historyList.innerHTML, /bdsp\.underground-run-15/);

  // Search by failure reason after clearing
  sandbox.clearHistoryFilters();
  els.historySearch.value = 'cursor timed out';
  sandbox.onHistoryFilter();
  assert.equal(els.historyCount.textContent, '1 of 2 runs');
  assert.match(els.historyList.innerHTML, /2026-11-25-su-01-testing-3/);

  // Group by program
  sandbox.clearHistoryFilters();
  els.historyGroup.checked = true;
  sandbox.onHistoryFilter();
  assert.match(els.historyList.innerHTML, /<tr class="group">/);
  assert.match(els.historyList.innerHTML, /Supplies/);
  assert.match(els.historyList.innerHTML, /Underground/);

  // Column sorting: click 'run' -> asc, click again -> desc
  els.historyGroup.checked = false;
  sandbox.sortHistory('run');
  assert.match(els.historyList.innerHTML, /data-sort="run" aria-sort="ascending"/);
  const idxFrlgAsc = els.historyList.innerHTML.indexOf('2026-11-25-su-01-testing-3');
  const idxBdspAsc = els.historyList.innerHTML.indexOf('2026-11-26-bdsp.underground-run-15');
  assert.ok(idxFrlgAsc < idxBdspAsc, 'expected ascending run order');

  sandbox.sortHistory('run');
  assert.match(els.historyList.innerHTML, /data-sort="run" aria-sort="descending"/);
  const idxFrlgDesc = els.historyList.innerHTML.indexOf('2026-11-25-su-01-testing-3');
  const idxBdspDesc = els.historyList.innerHTML.indexOf('2026-11-26-bdsp.underground-run-15');
  assert.ok(idxBdspDesc < idxFrlgDesc, 'expected descending run order');
});

test('Opening + Add Console loads /api/devices into datalists', async () => {
  const { sandbox, els } = createHubSandbox(sampleFixtures());
  sandbox.toggleAdd();
  await new Promise((r) => setImmediate(r));
  assert.match(els.serialList.innerHTML, /\/dev\/cu\.usbmodemA/);
  assert.match(els.captureList.innerHTML, /USB Video/);
});

test('Launch posts default mode and surfaces 409 conflict error banner', async () => {
  const routes = {
    ...sampleFixtures(),
    'POST /api/runs': {
      status: 409,
      json: { error: 'console console-a is busy with external run bdsp.underground (pid 80610)' },
    },
  };
  const { sandbox, els, fetchLog } = createHubSandbox(routes);
  await sandbox.loadPrograms();
  await sandbox.refreshAll();
  els.progSelect.value = 'frlg.supplies';
  els.fromSelect.value = '01-mail-and-repels';
  els.toSelect.value = '01-mail-and-repels';
  els.modeSelect.value = 'default';
  await sandbox.launch(false);
  const post = fetchLog.find((x) => x.method === 'POST' && x.url === '/api/runs');
  assert.ok(post, 'expected POST /api/runs');
  assert.equal(post.body.mode, 'default');
  assert.match(els.launchErr.textContent, /busy with external run/);
});

test('Launch sends the page\'s person token, and no token when the page has none', async () => {
  const posted = async (opts) => {
    const routes = { ...sampleFixtures(), 'POST /api/runs': { status: 201, json: {} } };
    const { sandbox, els, fetchLog } = createHubSandbox(routes, opts);
    await sandbox.loadPrograms();
    await sandbox.refreshAll();
    els.progSelect.value = 'frlg.supplies';
    await sandbox.launch(false);
    return fetchLog.find((x) => x.method === 'POST' && x.url === '/api/runs');
  };
  const withToken = await posted({ person: 'f00d' });
  assert.equal(withToken.headers['X-Gamepilot-Person'], 'f00d');
  assert.equal(withToken.headers['Content-Type'], 'application/json');
  const without = await posted({});
  assert.equal(without.headers['X-Gamepilot-Person'], undefined);
});

test('Series Run History entry links to /series/<id>/ with series tag', async () => {
  const routes = sampleFixtures();
  routes['GET /api/history'].json.entries.unshift({
    run: '2026-11-26-su-01-su-02-42',
    kind: 'series',
    game: 'frlg',
    game_name: 'Pokemon FireRed / LeafGreen',
    program: 'frlg.supplies',
    program_name: 'Supplies',
    group: 'Farming',
    checkpoint: '02-battle-medicine',
    from: '01-mail-and-repels',
    to: '02-battle-medicine',
    backend: 'switch',
    mode: 'testing',
    result: 'fail',
    at: '#3 mart',
    reason: 'menu timed out',
    started_ms: 1795800000000,
    ended_ms: 1795800090000,
    recorded: true,
  });
  const { sandbox, els } = createHubSandbox(routes);
  await sandbox.refreshAll();
  assert.equal(els.historyCount.textContent, '3 of 3 runs');
  assert.match(
    els.historyList.innerHTML,
    /http:\/\/Mac-mini\.local:47901\/series\/2026-11-26-su-01-su-02-42\//
  );
  assert.doesNotMatch(
    els.historyList.innerHTML,
    /\/runs\/2026-11-26-su-01-su-02-42\//
  );
  assert.match(els.historyList.innerHTML, /<span class="tag">series<\/span>/);
  assert.match(els.historyList.innerHTML, /01-mail-and-repels → <b>02-battle-medicine<\/b>/);
});

test('Hub CSS makes active run log box vertically resizable without max-height cap', () => {
  const { css } = loadWebAssets();
  const preBlock = css.match(/pre\s*\{[^}]*\}/);
  assert.ok(preBlock, 'expected pre rule in style.css');
  assert.match(preBlock[0], /resize:\s*vertical/);
  assert.match(preBlock[0], /overflow:\s*auto/);
  assert.match(preBlock[0], /max-height:\s*none/);
});

test('loadRuns preserves card/log DOM identity, appends incrementally, and respects active selection', async () => {
  const routes = sampleFixtures();
  const run = {
    id: 'run-1',
    console: 'console-b',
    program: 'frlg.supplies',
    command: 'gamepilot run ...',
    status: 'running',
    external: false,
    watch_url: 'http://127.0.0.1:57024/',
    logs: ['line 1', 'line 2'],
  };
  routes['GET /api/runs'] = () => ({ json: { runs: [{ ...run, logs: run.logs.slice() }] } });

  const { sandbox, els, setSelection } = createHubSandbox(routes);
  await sandbox.loadRuns();

  const card1 = els.runsList.children[0];
  assert.ok(card1, 'expected run card');
  const pre1 = findDescendants(card1, (n) => n.tagName === 'PRE')[0];
  assert.ok(pre1, 'expected log <pre>');
  assert.deepEqual(
    pre1.children.map((c) => c.textContent),
    ['line 1', 'line 2']
  );
  const firstLineNode = pre1.children[0];

  // Simulate new line appended while scrolled to bottom and no selection.
  pre1.scrollHeight = 400;
  pre1.scrollTop = 200; // scrollTop + clientHeight (200) >= scrollHeight - 4
  run.logs = ['line 1', 'line 2', 'line 3'];
  await sandbox.loadRuns();

  assert.equal(els.runsList.children[0], card1, 'run card DOM node should be reused');
  assert.equal(
    findDescendants(card1, (n) => n.tagName === 'PRE')[0],
    pre1,
    'log <pre> DOM node should be reused'
  );
  assert.equal(pre1.children[0], firstLineNode, 'existing log line node should not be recreated');
  assert.deepEqual(
    pre1.children.map((c) => c.textContent),
    ['line 1', 'line 2', 'line 3']
  );
  assert.equal(pre1.scrollTop, 400, 'should auto-scroll to bottom when at bottom without selection');

  // Simulate user selecting text inside log box while sliding window shifts.
  setSelection({
    isCollapsed: false,
    rangeCount: 1,
    anchorNode: firstLineNode,
    focusNode: pre1.children[1],
  });
  pre1.scrollTop = 200;
  pre1.scrollHeight = 500;
  run.logs = ['line 2', 'line 3', 'line 4'];
  await sandbox.loadRuns();

  assert.equal(pre1.children[0], firstLineNode, 'should not remove selected leading line');
  assert.deepEqual(
    pre1.children.map((c) => c.textContent),
    ['line 1', 'line 2', 'line 3', 'line 4']
  );
  assert.equal(pre1.scrollTop, 200, 'should not auto-scroll while user has selection in log');

  // Clear selection: next poll trims dropped leading lines and keeps overlapping middle nodes.
  setSelection({ isCollapsed: true, rangeCount: 0, anchorNode: null, focusNode: null });
  const line2Node = pre1.children[1];
  run.logs = ['line 2', 'line 3', 'line 4', 'line 5'];
  await sandbox.loadRuns();

  assert.equal(pre1.children[0], line2Node, 'overlapping line node should be preserved');
  assert.deepEqual(
    pre1.children.map((c) => c.textContent),
    ['line 2', 'line 3', 'line 4', 'line 5']
  );
});

const heldFixtures = (claim) => {
  const f = sampleFixtures();
  f['GET /api/consoles'].json.consoles[1].status = 'running';
  f['GET /api/consoles'].json.consoles[1].claim = claim;
  f['POST /api/consoles/console-b/stop'] = { json: { stopping: true } };
  f['POST /api/consoles/console-b/stop?force=1'] = { json: { stopping: true } };
  return f;
};

const heldRun = {
  state: 'held',
  kind: 'run',
  id: 'supplies-20261129-120000',
  owner: 'plza',
  since_ms: 0,
  stop_asked_by: null,
  watch_port: 47913,
};

test('A held console names its holder and links its watch page', async () => {
  const { sandbox, els } = createHubSandbox(heldFixtures(heldRun));
  await sandbox.refreshAll();
  assert.match(els.consolesGrid.innerHTML, /Held by run <strong>supplies-20261129-120000<\/strong> \(plza,/);
  assert.match(els.consolesGrid.innerHTML, /http:\/\/Mac-mini\.local:47913\//);
});

test('Stop on a held console posts the console Stop', async () => {
  const { sandbox, fetchLog } = createHubSandbox(heldFixtures(heldRun));
  await sandbox.refreshAll();
  await sandbox.stopConsole('console-b', false);
  assert.ok(fetchLog.some((c) => c.method === 'POST' && c.url === '/api/consoles/console-b/stop'));
});

test('Once a stop was asked, the button forces', async () => {
  const { sandbox, els } = createHubSandbox(
    heldFixtures({ ...heldRun, stop_asked_by: 'difan (Ctrl-C)' })
  );
  await sandbox.refreshAll();
  assert.match(els.consolesGrid.innerHTML, /stopConsole\('console-b', true\)">Force Stop/);
});

const heldSession = {
  state: 'held',
  kind: 'session',
  id: 'console-b-session',
  owner: 'hub',
  since_ms: 0,
  stop_asked_by: null,
  watch_port: 47913,
};

test('A session console card shows idle, Run slot, and Hand slot states', async () => {
  const idleFix = heldFixtures(heldSession);
  idleFix['GET /api/consoles'].json.consoles[1].status = 'session';
  idleFix['GET /api/consoles'].json.consoles[1].slot = null;
  const idle = createHubSandbox(idleFix);
  await idle.sandbox.refreshAll();
  assert.match(idle.els.consolesGrid.innerHTML, /Session, idle \(<strong>console-b-session<\/strong>/);

  const runFix = heldFixtures(heldSession);
  runFix['GET /api/consoles'].json.consoles[1].status = 'running';
  runFix['GET /api/consoles'].json.consoles[1].slot = {
    kind: 'run',
    id: 'supplies-99',
    owner: 'alice',
    pid: 4242,
    run_folder: '/runs/2026-12-31-supplies-99',
    since: '2026-12-31T07:00:00Z',
    stop_asked_by: 'phone',
  };
  const runCard = createHubSandbox(runFix);
  await runCard.sandbox.refreshAll();
  assert.match(runCard.els.consolesGrid.innerHTML, /Run <strong>supplies-99<\/strong> \(alice, 2026-12-31-supplies-99,/);
  assert.match(runCard.els.consolesGrid.innerHTML, /stopping \(asked by phone\)/);
  assert.match(runCard.els.consolesGrid.innerHTML, /stopConsole\('console-b', true\)">Force Stop/);
  assert.match(runCard.els.consolesGrid.innerHTML, /http:\/\/Mac-mini\.local:47913\//);

  const handFix = heldFixtures(heldSession);
  handFix['GET /api/consoles'].json.consoles[1].status = 'hand';
  handFix['GET /api/consoles'].json.consoles[1].slot = {
    kind: 'hand',
    id: 'hand-3',
    owner: 'bob',
    pid: 5151,
    run_folder: null,
    since: '2026-12-31T07:05:00Z',
    stop_asked_by: null,
  };
  const handCard = createHubSandbox(handFix);
  await handCard.sandbox.refreshAll();
  assert.match(handCard.els.consolesGrid.innerHTML, /class="pill hand">hand/);
  assert.match(handCard.els.consolesGrid.innerHTML, /Driven by <strong>bob<\/strong>/);
});

test('A Switch console card shows the keep-awake in force and a button to turn it off', async () => {
  const { sandbox, els } = createHubSandbox(sampleFixtures());
  await sandbox.refreshAll();
  assert.match(els.consolesGrid.innerHTML, /Keep-awake: the run's default/);
  assert.match(els.consolesGrid.innerHTML, /setKeepAwake\('console-b', false\)">Keep Awake Off/);
});

test('A console toggled off says who did it and offers to turn it back on', async () => {
  const f = sampleFixtures();
  f['GET /api/consoles'].json.consoles[1].keepawake =
    { on: false, seconds: 180, key: 'RStickNudge', by: 'difan', at_ms: 0 };
  const { sandbox, els } = createHubSandbox(f);
  await sandbox.refreshAll();
  assert.match(els.consolesGrid.innerHTML, /Keep-awake: off \(by difan\)/);
  assert.match(els.consolesGrid.innerHTML, /setKeepAwake\('console-b', true\)">Keep Awake On/);
});

test('A console occupied outside GamePilot says by what, and offers View', async () => {
  const f = sampleFixtures();
  Object.assign(f['GET /api/consoles'].json.consoles[1], {
    status: 'occupied',
    occupant: { pid: 80238, command: 'SerialPrograms', app: 'Pokémon Automation',
      text: 'Pokémon Automation (SerialPrograms, pid 80238)' },
  });
  const { sandbox, els } = createHubSandbox(f);
  await sandbox.refreshAll();
  assert.match(els.consolesGrid.innerHTML, /class="pill occupied">occupied/);
  assert.match(els.consolesGrid.innerHTML,
    /Occupied outside GamePilot: <strong>Pokémon Automation<\/strong> \(SerialPrograms, pid 80238\)/);
  assert.match(els.consolesGrid.innerHTML, /viewStart\('console-b'\)"[^>]*>View</);
  // Take Control needs manual control (manual.js), which this page does not load.
  assert.doesNotMatch(els.consolesGrid.innerHTML, /Take Control/);
});

test('The keep-awake button posts the console toggle', async () => {
  const f = sampleFixtures();
  f['POST /api/consoles/console-b/keepawake?on=0'] = { json: { console: 'console-b' } };
  const { sandbox, fetchLog } = createHubSandbox(f);
  await sandbox.refreshAll();
  await sandbox.setKeepAwake('console-b', false);
  assert.ok(fetchLog.some((c) => c.method === 'POST' && c.url === '/api/consoles/console-b/keepawake?on=0'));
});

// ---------------------------------------------------------------------------
// Manual control, end to end (docs/design/Hub-Manual-Control.md): the real hub
// (src/_build/default/bin/gamepilot.exe ui --manual-control local), a fake
// daemon that speaks the protocol's JSON-RPC lines on 127.0.0.1 and records
// what it is sent, and a session claim naming it (hold_session.exe). The page's
// app.js and manual.js run in a vm whose fetch goes to the hub, over a fake DOM
// that makes any element asked for. No console and no real daemon. Skipped when
// the dune build is missing, except in CI (CI set), where they must run.

const repoSrc = path.resolve(webDir, '../..');
const hubExe = path.join(repoSrc, '_build/default/bin/gamepilot.exe');
const holdExe = path.join(repoSrc, '_build/default/hub/test/hold_session.exe');
const haveBuild = fs.existsSync(hubExe) && fs.existsSync(holdExe);
const skipE2E = !haveBuild && !process.env.CI && 'needs the dune build';
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// The fake daemon: answers hello, lease.acquire and submit, sends each
// submit's batch_done at seq 42, and refuses a press of Home as mGBA does.
// [connections]: how many were opened and how many have closed. With
// [state.refuseNextSubmit], the next submit is refused as a lease another
// client took (the hub's lease lapsed and padbridge took it).
async function startFakeDaemon() {
  const net = await import('node:net');
  const received = [];
  const connections = { opened: 0, closed: 0 };
  const state = { refuseNextSubmit: false };
  const server = net.createServer((sock) => {
    connections.opened += 1;
    sock.on('close', () => { connections.closed += 1; });
    let buf = '';
    const reply = (m) => sock.write(JSON.stringify(m) + '\n');
    sock.on('data', (chunk) => {
      buf += chunk;
      let i;
      while ((i = buf.indexOf('\n')) >= 0) {
        const msg = JSON.parse(buf.slice(0, i));
        buf = buf.slice(i + 1);
        received.push(msg);
        if (msg.id === undefined) continue;
        const p = msg.params || {};
        if (msg.method === 'hello') {
          reply({ jsonrpc: '2.0', id: msg.id, result: {
            protocol: 1, daemon: 'fake/0.1', probe_kinds: [],
            backend: { kind: 'mgba', game_code: 'BPRE', frame_rate: 59.7275, width: 240, height: 160,
              viewport: { x: 0, y: 0, w: 1, h: 1 }, game_size: { width: 240, height: 160 } } } });
        } else if (msg.method === 'lease.acquire') {
          reply({ jsonrpc: '2.0', id: msg.id, result: { lease: { owner: p.owner, client: 'x', held_ms: 0, ttl_ms: 60000 } } });
        } else if (msg.method === 'submit' && state.refuseNextSubmit) {
          state.refuseNextSubmit = false;
          reply({ jsonrpc: '2.0', id: msg.id, error: { code: -32004, message: 'input lease held by padbridge:me',
            data: { owner: 'padbridge:me', client: 'padbridge', held_ms: 10, ttl_ms: 30000 } } });
        } else if (msg.method === 'submit' && p.commands[0].press.includes('Home')) {
          reply({ jsonrpc: '2.0', id: msg.id, error: { code: -32602, message: 'backend mgba has no button Home',
            data: { backend: 'mgba', button: 'Home' } } });
        } else if (msg.method === 'keepawake.set') {
          reply({ jsonrpc: '2.0', id: msg.id, result: { seconds: p.seconds, key: p.key } });
        } else if (msg.method === 'submit') {
          reply({ jsonrpc: '2.0', id: msg.id, result: { batch_id: p.batch_id, start_seq: 40 } });
          reply({ jsonrpc: '2.0', method: 'batch_done', params: { batch_id: p.batch_id, seq: 42, t_ms: 700.5 } });
        } else {
          reply({ jsonrpc: '2.0', id: msg.id, result: {} });
        }
      }
    });
    sock.on('error', () => {});
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  return { port: server.address().port, received, connections, state, close: () => server.close() };
}

async function freePort() {
  const net = await import('node:net');
  const s = net.createServer();
  await new Promise((r) => s.listen(0, '127.0.0.1', r));
  const { port } = s.address();
  await new Promise((r) => s.close(r));
  return port;
}

async function waitFor(what, check, ms = 5000) {
  const end = Date.now() + ms;
  for (;;) {
    const v = await check().catch(() => undefined);
    if (v) return v;
    if (Date.now() > end) throw new Error('timed out waiting for ' + what);
    await sleep(50);
  }
}

// The real hub over a temp runs folder with one mGBA console "b", its claim
// held by a session whose daemon is the fake. [flags]: the hub's extra flags.
async function startManualHub(flags, watchPort) {
  const { spawn } = await import('node:child_process');
  const os = await import('node:os');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hub-manual-'));
  const config = path.join(dir, 'consoles.json');
  fs.writeFileSync(config, JSON.stringify({ consoles: [{ id: 'b', name: 'B', backend: 'mgba', mgba_port: 47810 }] }));
  const daemon = await startFakeDaemon();
  const holdArgs = [path.join(dir, '.consoles'), 'b', String(daemon.port)];
  if (watchPort) holdArgs.push(String(watchPort));
  const holder = spawn(holdExe, holdArgs, { stdio: ['pipe', 'pipe', 'inherit'] });
  await waitFor('the claim', async () => fs.existsSync(path.join(dir, '.consoles', 'b', 'claim.json')));
  const port = await freePort();
  const hub = spawn(hubExe, ['ui', '--port', String(port), '--runs-dir', dir, '--config', config, ...flags], { stdio: 'ignore' });
  const base = `http://127.0.0.1:${port}`;
  await waitFor('the hub', async () => (await fetch(base + '/api/manual')).ok);
  return {
    base,
    daemon,
    killHub: () => hub.kill(),
    async stop() {
      const exited = (p) =>
        p.exitCode !== null || p.signalCode !== null ? null : new Promise((r) => p.once('exit', r));
      const ends = [exited(hub), exited(holder)];
      hub.kill();
      holder.stdin.end();
      daemon.close();
      await Promise.all(ends);
      fs.rmSync(dir, { recursive: true, force: true });
    },
  };
}

// The page's scripts in a vm: fetch goes to the hub, any element id exists,
// and the document's key handlers are kept so the test can press keys.
// [opts.pad]: the gamepad navigator.getGamepads() gives (a test changes its
// buttons and axes); [opts.focus]: { focused } that document.hasFocus() reads;
// [opts.fetch]: fetches in place of the real fetch.
function loadPageAgainst(base, opts = {}) {
  const { script } = loadWebAssets();
  const manualScript = fs.readFileSync(path.join(webDir, 'manual.js'), 'utf8');
  const viewScript = fs.readFileSync(path.join(webDir, 'view.js'), 'utf8');
  const els = {};
  const handlers = {};
  const getEl = (id) => (els[id] ||= makeFakeElement(id));
  const document = {
    getElementById: getEl,
    createElement: (tag) => makeFakeElement('', tag),
    createTextNode: (text) => ({ nodeType: 3, textContent: String(text), parentNode: null }),
    querySelectorAll: () => [],
    addEventListener: (type, fn) => (handlers[type] = fn),
    hasFocus: () => (opts.focus ? opts.focus.focused : true),
  };
  const sandbox = {
    document,
    navigator: { getGamepads: () => (opts.pad ? [opts.pad] : []) },
    window: {
      location: { hostname: '127.0.0.1', pathname: '/', search: '' },
      history: { replaceState() {} },
      getSelection: () => ({ isCollapsed: true, rangeCount: 0 }),
      addEventListener() {},
      ...(opts.open ? { open: opts.open } : {}),
    },
    fetch: (url, init) => (opts.fetch || fetch)(/^https?:\/\//.test(url) ? url : base + url, init),
    URLSearchParams,
    setInterval: () => 0,
    clearInterval: () => {},
    setTimeout,
    encodeURIComponent,
    parseInt,
    console,
  };
  vm.createContext(sandbox);
  vm.runInContext(script, sandbox);
  vm.runInContext(manualScript, sandbox);
  vm.runInContext(viewScript, sandbox);
  const key = (code) =>
    handlers.keydown({ code, repeat: false, ctrlKey: false, altKey: false, metaKey: false,
      target: { tagName: 'BODY' }, preventDefault() {} });
  const keyup = (code) => handlers.keyup({ code });
  return { sandbox, els: getEl, key, keyup };
}

const takeControlOnCard = (page) =>
  /manualStart\('b'\)"\s*>Take Control</.test(page.els('consolesGrid').innerHTML);

const logLines = (page) => page.els('manualLog').innerHTML.match(/<li[^>]*>[^<]*<\/li>/g) || [];

test('Manual control: a keydown lights its cap, reaches the daemon as a tap, and logs its seq',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    assert.equal(page.els('manualSection').classList.contains('hidden'), true);
    await page.sandbox.manualStart('b');
    assert.equal(page.els('manualSection').classList.contains('hidden'), false);
    assert.equal(page.els('manualState').textContent, 'b: driving');
    page.key('KeyX');
    assert.equal(page.els('manualKey-KeyX').classList.contains('down'), true);
    // Rapid presses while a tap is already in flight are ignored (no queue buildup).
    page.key('KeyZ');
    page.key('KeyA');
    await waitFor('the log line', async () => logLines(page).length === 1);
    await sleep(100);
    assert.equal(logLines(page).length, 1);
    assert.match(logLines(page)[0], /class="ok">A · seq 42 · \d+ ms/);
    const submits = hub.daemon.received.filter((m) => m.method === 'submit');
    assert.equal(submits.length, 1);
    assert.deepEqual(submits[0].params.commands, [{ press: ['A'], hold_ms: 100, cooldown_ms: 50 }]);
    const lease = hub.daemon.received.find((m) => m.method === 'lease.acquire');
    assert.match(lease.params.owner, /^hub-manual:/);
  } finally {
    await hub.stop();
  }
});

test('Manual control: a poll the hub answered before Take Control does not undo it',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    // The hub's answer to the next poll reaches the page only once let go.
    let holdNext = false;
    let answered;
    let letGo;
    const hubAnswered = new Promise((r) => (answered = r));
    const held = new Promise((r) => (letGo = r));
    const page = loadPageAgainst(hub.base, {
      fetch: async (url, init) => {
        const hold = holdNext && url.endsWith('/api/manual');
        if (hold) holdNext = false;
        const reply = await fetch(url, init);
        if (hold) {
          answered();
          await held;
        }
        return reply;
      },
    });
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    holdNext = true;
    const poll = page.sandbox.loadManual();
    await hubAnswered;
    await page.sandbox.manualStart('b');
    letGo();
    await poll;
    assert.equal(page.els('manualState').textContent, 'b: driving');
    assert.equal(page.els('manualSection').classList.contains('hidden'), false);
    // The next poll's answer is applied again.
    await fetch(hub.base + '/api/consoles/b/manual/stop',
      { method: 'POST', headers: { 'X-GamePilot-Control': '1' } });
    await page.sandbox.loadManual();
    assert.equal(page.els('manualSection').classList.contains('hidden'), true);
  } finally {
    await hub.stop();
  }
});

test('Manual control: Take Control of a manual session holds one connection and takes the lease over until Leave',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    for (const code of ['KeyX', 'KeyZ', 'ArrowUp']) {
      const before = logLines(page).length;
      page.key(code);
      await waitFor('the log line', async () => logLines(page).length === before + 1);
    }
    const daemon = hub.daemon;
    assert.equal(daemon.received.filter((m) => m.method === 'submit').length, 3);
    assert.equal(daemon.received.filter((m) => m.method === 'hello').length, 1);
    const leases = daemon.received.filter((m) => m.method === 'lease.acquire');
    assert.equal(leases.length, 1);
    assert.equal(leases[0].params.take_over, true);
    assert.equal(daemon.connections.opened, 1);
    assert.equal(daemon.connections.closed, 0);
    await page.sandbox.manualLeave();
    await waitFor('the connection to close', async () => daemon.connections.closed === 1);
  } finally {
    await hub.stop();
  }
});

test('Manual control: a lease another client took while it lapsed is taken back and the tap still lands',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    hub.daemon.state.refuseNextSubmit = true;
    page.key('KeyX');
    await waitFor('the log line', async () => logLines(page).length === 1);
    assert.match(logLines(page)[0], /class="ok">A · seq 42/);
    const leases = hub.daemon.received.filter((m) => m.method === 'lease.acquire');
    assert.equal(leases.length, 2);
    assert.ok(leases.every((m) => m.params.take_over === true));
  } finally {
    await hub.stop();
  }
});

test('Manual control: held stick keys stream 100 ms tilts until let go, diagonals scaled',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    page.key('KeyI');
    page.key('KeyL');
    const submits = () => hub.daemon.received.filter((m) => m.method === 'submit');
    await waitFor('three tilts', async () => submits().length >= 3);
    page.keyup('KeyI');
    page.keyup('KeyL');
    await waitFor('the stream to end', async () => logLines(page).length === 1);
    const n = submits().length;
    await sleep(200);
    assert.equal(submits().length, n);
    assert.match(logLines(page)[0], new RegExp(`class="ok">left stick ×${n} · last seq 42`));
    assert.deepEqual(submits()[1].params.commands,
      [{ press: [], left_stick: [0.71, 0.71], hold_ms: 100, cooldown_ms: 0 }]);
  } finally {
    await hub.stop();
  }
});

test('Manual control: a tap the daemon refuses is logged with why',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    page.key('KeyH');
    await waitFor('the log line', async () => logLines(page).length === 1);
    assert.match(logLines(page)[0], /class="refused">Home · daemon error -32602/);
  } finally {
    await hub.stop();
  }
});

// A standard-mapping pad: 17 buttons (1 is the right face button, A), 4 axes.
function fakePad(id) {
  return {
    id,
    connected: true,
    axes: [0, 0, 0, 0],
    buttons: Array.from({ length: 17 }, () => ({ pressed: false })),
  };
}

test('Manual control: the gamepad drives only while the page has focus, and names the console',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const pad = fakePad('Pro Controller');
    const focus = { focused: false };
    const page = loadPageAgainst(hub.base, { pad, focus });
    const line = () => page.els('manualGamepad').textContent;
    const submits = () => hub.daemon.received.filter((m) => m.method === 'submit');
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    page.sandbox.pollGamepad();
    assert.equal(line(), 'Gamepad: Pro Controller');
    await page.sandbox.manualStart('b');
    page.sandbox.pollGamepad();
    assert.equal(line(), 'Gamepad: Pro Controller (drives b while this page has focus)');
    // Unfocused: a press and a tilt reach nothing.
    pad.buttons[1].pressed = true;
    pad.axes = [0, -1, 0, 0];
    page.sandbox.pollGamepad();
    await sleep(200);
    assert.equal(submits().length, 0);
    // Focus back with A still down: no tap for it; let go and press again: a tap.
    pad.axes = [0, 0, 0, 0];
    focus.focused = true;
    page.sandbox.pollGamepad();
    assert.equal(line(), 'Gamepad: Pro Controller → b');
    await sleep(200);
    assert.equal(submits().length, 0);
    pad.buttons[1].pressed = false;
    page.sandbox.pollGamepad();
    pad.buttons[1].pressed = true;
    page.sandbox.pollGamepad();
    await waitFor('the tap', async () => submits().length === 1);
    assert.deepEqual(submits()[0].params.commands, [{ press: ['A'], hold_ms: 100, cooldown_ms: 50 }]);
  } finally {
    await hub.stop();
  }
});

test('Keep-awake off from the hub reaches the session\'s daemon and answers a watch page',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub([]);
  try {
    const r = await fetch(hub.base + '/api/consoles/b/keepawake?on=0', { method: 'POST' });
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('access-control-allow-origin'), '*');
    const body = await r.json();
    assert.equal(body.keepawake.on, false);
    const set = hub.daemon.received.find((m) => m.method === 'keepawake.set');
    assert.deepEqual(set.params, { seconds: 0, key: 'RStickNudge' });
    const consoles = await (await fetch(hub.base + '/api/consoles')).json();
    assert.equal(consoles.consoles[0].keepawake.on, false);
  } finally {
    await hub.stop();
  }
});

test('Manual control is off without --manual-control: panel hidden, taps 403',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub([]);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await sleep(300);
    assert.equal(page.els('manualSection').classList.contains('hidden'), true);
    assert.doesNotMatch(page.els('consolesGrid').innerHTML, /Take Control/);
    assert.match(page.els('consolesGrid').innerHTML, /viewStart\('b'\)"[^>]*>View</);
    const r = await fetch(hub.base + '/api/consoles/b/manual/start', {
      method: 'POST',
      headers: { 'X-GamePilot-Control': '1' },
    });
    assert.equal(r.status, 403);
    assert.equal(hub.daemon.received.length, 0);
  } finally {
    await hub.stop();
  }
});

test('Manual control refuses a post without the control header',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const r = await fetch(hub.base + '/api/consoles/b/manual/start', { method: 'POST' });
    assert.equal(r.status, 403);
  } finally {
    await hub.stop();
  }
});

test('Manual control allows same-host watch-page CORS preflight and rejects other sites',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const ok = await fetch(hub.base + '/api/consoles/b/manual/press', {
      method: 'OPTIONS',
      headers: { Origin: 'http://127.0.0.1:47901' },
    });
    assert.equal(ok.status, 204);
    assert.equal(ok.headers.get('access-control-allow-origin'), 'http://127.0.0.1:47901');
    assert.match(ok.headers.get('access-control-allow-headers') || '', /X-GamePilot-Control/);

    const foreign = await fetch(hub.base + '/api/consoles/b/manual/press', {
      method: 'OPTIONS',
      headers: { Origin: 'https://evil.example' },
    });
    assert.equal(foreign.headers.get('access-control-allow-origin'), null);
  } finally {
    await hub.stop();
  }
});

test('Manual control: with the hub gone, a tap is logged as unreachable and the next one still goes',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    hub.killHub();
    await sleep(200);
    page.key('KeyX');
    await waitFor('the first line', async () => logLines(page).length === 1);
    page.key('KeyZ');
    await waitFor('the second line', async () => logLines(page).length === 2);
    assert.match(logLines(page)[0], /class="refused">B · hub unreachable/);
    await page.sandbox.loadManual();
    assert.equal(page.els('manualState').textContent, 'b: driving');
    await page.sandbox.manualLeave();
    assert.equal(page.els('manualSection').classList.contains('hidden'), true);
  } finally {
    await hub.stop();
  }
});

test('View opens a dedicated watch page for the daemon on a console and sends it nothing',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub([], 47999);
  try {
    const tabs = [];
    const open = () => {
      const tab = { location: { href: '' }, closed: false, close() { this.closed = true; } };
      tabs.push(tab);
      return tab;
    };
    const page = loadPageAgainst(hub.base, { open });
    await page.sandbox.refreshAll();
    await page.sandbox.viewStart('b');
    assert.equal(tabs.length, 1);
    assert.equal(tabs[0].location.href, 'http://127.0.0.1:47999/');
    assert.equal(tabs[0].closed, false);
    assert.equal(page.els('viewSection').classList.contains('hidden'), false);
    assert.equal(page.els('viewWatchLink').href, 'http://127.0.0.1:47999/');
    assert.match(page.els('viewState').textContent, /b: the GamePilot daemon's page \(port 47999\)/);
    assert.match(page.els('consolesGrid').innerHTML, /viewStop\(\)">Stop View/);
    await page.sandbox.viewStop();
    assert.equal(tabs[0].closed, true);
    assert.equal(page.els('viewSection').classList.contains('hidden'), true);
    assert.equal(hub.daemon.received.length, 0);
  } finally {
    await hub.stop();
  }
});

test('View cleans up when its watch tab is closed, and closes the tab when refused',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub([], 47999);
  try {
    const tabs = [];
    const open = () => {
      const tab = { location: { href: '' }, closed: false, close() { this.closed = true; } };
      tabs.push(tab);
      return tab;
    };
    const page = loadPageAgainst(hub.base, { open });
    await page.sandbox.refreshAll();
    await page.sandbox.viewStart('b');
    assert.equal(tabs.length, 1);
    assert.equal(tabs[0].location.href, 'http://127.0.0.1:47999/');
    // Closing the watch tab stops the view on the next renewal tick.
    tabs[0].closed = true;
    await page.sandbox.viewRenew();
    assert.equal(page.els('viewSection').classList.contains('hidden'), true);
    // A refused view closes the tab it opened and shows the error.
    await page.sandbox.viewStart('no-such-console');
    assert.equal(tabs.length, 2);
    assert.equal(tabs[1].closed, true);
    assert.notEqual(page.els('viewErr').textContent, '');
    assert.equal(page.els('viewSection').classList.contains('hidden'), false);
  } finally {
    await hub.stop();
  }
});

test('View refuses a held console whose daemon has no page yet, starting nothing',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub([]);
  try {
    const r = await fetch(hub.base + '/api/consoles/b/view/start', { method: 'POST' });
    assert.equal(r.status, 404);
    assert.match((await r.json()).error, /held/);
    assert.equal(hub.daemon.received.length, 0);
  } finally {
    await hub.stop();
  }
});

test('A console command given the hub\'s runs folder finds the claims the hub reads there',
  { skip: skipE2E }, async () => {
  const { spawn, spawnSync } = await import('node:child_process');
  const os = await import('node:os');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hub-claims-'));
  const other = fs.mkdtempSync(path.join(os.tmpdir(), 'hub-claims-env-'));
  const config = path.join(dir, 'consoles.json');
  fs.writeFileSync(config, JSON.stringify({ consoles: [{ id: 'b', name: 'B', backend: 'mgba', mgba_port: 47810 }] }));
  const holder = spawn(holdExe, [path.join(dir, '.consoles'), 'b', '1'], { stdio: ['pipe', 'pipe', 'inherit'] });
  try {
    await waitFor('the claim', async () => fs.existsSync(path.join(dir, '.consoles', 'b', 'claim.json')));
    const r = spawnSync(hubExe, ['console', 'watch', '--console', 'b', '--runs-dir', dir, '--config', config],
      { env: { ...process.env, GAMEPILOT_RUNS: other }, encoding: 'utf8', timeout: 10000 });
    assert.equal(r.status, 0);
    assert.match(r.stdout, /session manual-test/);
    assert.equal(fs.existsSync(path.join(other, '.consoles')), false);
  } finally {
    const exited = new Promise((res) => holder.once('exit', res));
    holder.stdin.end();
    await exited;
    fs.rmSync(dir, { recursive: true, force: true });
    fs.rmSync(other, { recursive: true, force: true });
  }
});

test('Manual control: a session that cannot start is tried twice, then reads failed with why',
  { skip: skipE2E }, async () => {
  const { spawn } = await import('node:child_process');
  const os = await import('node:os');
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'hub-failed-'));
  const config = path.join(dir, 'consoles.json');
  fs.writeFileSync(config, JSON.stringify({ consoles: [{ id: 'b', name: 'B', backend: 'mgba', mgba_port: 47810 }] }));
  const port = await freePort();
  const hub = spawn(hubExe, ['ui', '--port', String(port), '--runs-dir', dir, '--config', config, '--manual-control', 'local'],
    { stdio: 'ignore', env: { ...process.env, GAMEPILOT_DAEMON: path.join(dir, 'no-daemon') } });
  const base = `http://127.0.0.1:${port}`;
  try {
    await waitFor('the hub', async () => (await fetch(base + '/api/manual')).ok);
    const r = await fetch(base + '/api/consoles/b/manual/start',
      { method: 'POST', headers: { 'X-GamePilot-Control': '1' } });
    assert.equal((await r.json()).state, 'starting');
    const failed = await waitFor('failed', async () => {
      const c = (await (await fetch(base + '/api/manual')).json()).consoles[0];
      return c && c.state === 'failed' ? c : undefined;
    }, 15000);
    assert.match(failed.error, /console b's session ended before its daemon was up: .+gamepilot-hub-manual-b\.out/);
    const history = fs.readFileSync(path.join(dir, '.consoles', 'b', 'history.jsonl'), 'utf8');
    assert.equal(history.split('\n').filter((l) => l.includes('"taken"')).length, 2);
  } finally {
    const exited = new Promise((res) => hub.once('exit', res));
    hub.kill();
    await exited;
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

test('View on a console with a daemon links its watch page; Take Control opens it driving',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local'], 47999);
  try {
    const tabs = [];
    const open = () => {
      const tab = { location: { href: '' }, closed: false, close() { this.closed = true; } };
      tabs.push(tab);
      return tab;
    };
    const page = loadPageAgainst(hub.base, { open });
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    assert.match(page.els('consolesGrid').innerHTML,
      /<a class="btn-link" href="http:\/\/127\.0\.0\.1:47999\/" target="_blank"[^>]*>View<\/a>/);
    await page.sandbox.manualStart('b');
    assert.equal(tabs.length, 1);
    assert.equal(tabs[0].location.href, 'http://127.0.0.1:47999/?drive=1');
    assert.equal(tabs[0].closed, false);
  } finally {
    await hub.stop();
  }
});

test('Take Control refused closes the tab it opened',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const tabs = [];
    const open = () => {
      const tab = { location: { href: '' }, closed: false, close() { this.closed = true; } };
      tabs.push(tab);
      return tab;
    };
    const page = loadPageAgainst(hub.base, { open });
    await page.sandbox.refreshAll();
    await page.sandbox.manualStart('nope');
    assert.equal(tabs.length, 1);
    assert.equal(tabs[0].closed, true);
    assert.notEqual(page.els('manualErr').textContent, '');
  } finally {
    await hub.stop();
  }
});

test('Manual control: Take Control holds a Hand Run_slot, blocks runs, and Leave frees it while keeping the session',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    const driven = (await (await fetch(hub.base + '/api/consoles')).json()).consoles[0];
    assert.equal(driven.status, 'hand');
    assert.equal(driven.slot.kind, 'hand');
    const blocked = await fetch(hub.base + '/api/runs', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ console: 'b', program: 'frlg.supplies' }),
    });
    assert.equal(blocked.status, 409);
    assert.match((await blocked.json()).error, /driven by/);
    await page.sandbox.manualLeave();
    const idle = (await (await fetch(hub.base + '/api/consoles')).json()).consoles[0];
    assert.equal(idle.status, 'session');
    assert.equal(idle.slot, null);
    assert.equal(idle.claim.kind, 'session');
  } finally {
    await hub.stop();
  }
});

test('Manual control: console stop with --force releases the Hand Run_slot without killing the hub or session',
  { skip: skipE2E }, async () => {
  const hub = await startManualHub(['--manual-control', 'local']);
  try {
    const page = loadPageAgainst(hub.base);
    await page.sandbox.refreshAll();
    await waitFor('the card\'s Take Control', async () => takeControlOnCard(page));
    await page.sandbox.manualStart('b');
    page.key('KeyX');
    await waitFor('the tap', async () => logLines(page).length === 1);
    const stopRes = await fetch(hub.base + '/api/consoles/b/stop?force=1', { method: 'POST' });
    assert.equal(stopRes.status, 200);
    await waitFor('hand slot released', async () => {
      const c = (await (await fetch(hub.base + '/api/consoles')).json()).consoles[0];
      return c.status === 'session' && c.slot === null;
    });
    await waitFor('daemon lease closed', async () => hub.daemon.connections.closed === 1);
    const manualStatus = await (await fetch(hub.base + '/api/manual')).json();
    assert.deepEqual(manualStatus.consoles, []);
  } finally {
    await hub.stop();
  }
});

test('Disk-floor banner is hidden when ok and shown with warn/refuse classes', async () => {
  const routes = sampleFixtures();
  routes['GET /api/consoles'].json.disk_floor = {
    status: 'ok',
    free_gib: 80,
    message: 'disk free: 80.00 GiB',
  };
  const { els, sandbox } = createHubSandbox(routes);
  await sandbox.loadConsoles();
  assert.equal(els.diskBanner.classList.contains('hidden'), true);
  assert.equal(els.diskBanner.textContent, '');

  routes['GET /api/consoles'].json.disk_floor = {
    status: 'warn',
    free_gib: 25,
    message: 'low disk space: 25.00 GiB free (under 50 GiB floor)',
  };
  await sandbox.loadConsoles();
  assert.equal(els.diskBanner.classList.contains('hidden'), false);
  assert.equal(els.diskBanner.classList.contains('warn'), true);
  assert.equal(els.diskBanner.classList.contains('refuse'), false);
  assert.match(els.diskBanner.textContent, /25\.00 GiB/);

  routes['GET /api/consoles'].json.disk_floor = {
    status: 'refuse',
    free_gib: 4,
    message: 'refusing run: 4.00 GiB free (under 10 GiB floor)',
  };
  await sandbox.loadConsoles();
  assert.equal(els.diskBanner.classList.contains('hidden'), false);
  assert.equal(els.diskBanner.classList.contains('warn'), false);
  assert.equal(els.diskBanner.classList.contains('refuse'), true);
  assert.match(els.diskBanner.textContent, /4\.00 GiB/);
});

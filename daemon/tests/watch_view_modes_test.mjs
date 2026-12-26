#!/usr/bin/env node
// Unit tests for the Fit width (Theater) and Fullscreen view modes
// (daemon/watch/page/watch_view.js) on the live watch page
// ({watch.html,watch.css,watch_frame.js,watch_sidebar.js}) and the hub's
// finished-run page ({run.html,run.css,run_frames.js}), and for the queue's list
// on a series' page (watch_run.js), using Node's built-in node:test and vm (zero
// npm packages).
//
// Run: node --test daemon/tests/watch_view_modes_test.mjs

import test from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";

const pageDir = path.resolve(
  path.dirname(new URL(import.meta.url).pathname),
  "../watch/page"
);

function makeClassList() {
  const set = new Set();
  return {
    add(...names) {
      for (const n of names) if (n) set.add(n);
    },
    remove(...names) {
      for (const n of names) set.delete(n);
    },
    contains(name) {
      return set.has(name);
    },
    toggle(name, force) {
      if (force === undefined) {
        if (set.has(name)) {
          set.delete(name);
          return false;
        }
        set.add(name);
        return true;
      }
      if (force) {
        set.add(name);
        return true;
      }
      set.delete(name);
      return false;
    },
  };
}

function makeElement(id, extra = {}) {
  const listeners = new Map();
  const attrs = new Map();
  const el = {
    id,
    classList: makeClassList(),
    dataset: {},
    style: {},
    hidden: false,
    title: "",
    textContent: "",
    value: "",
    href: "",
    width: 0,
    height: 0,
    clientWidth: 800,
    clientHeight: 600,
    childElementCount: 0,
    addEventListener(type, fn) {
      if (!listeners.has(type)) listeners.set(type, []);
      listeners.get(type).push(fn);
    },
    dispatchEvent(type, ev = {}) {
      for (const fn of listeners.get(type) || []) fn(ev);
    },
    setAttribute(name, val) {
      attrs.set(name, String(val));
    },
    getAttribute(name) {
      return attrs.has(name) ? attrs.get(name) : null;
    },
    removeAttribute(name) {
      attrs.delete(name);
    },
    replaceChildren() {},
    append() {},
    getBoundingClientRect() {
      return { left: 0, top: 0, width: el.clientWidth, height: el.clientHeight };
    },
    ...extra,
  };
  return el;
}

function createWatchEnv(opts = {}) {
  const storage = new Map(Object.entries(opts.storage || {}));
  const localStorage = {
    getItem: (k) => (storage.has(k) ? storage.get(k) : null),
    setItem: (k, v) => storage.set(k, String(v)),
  };

  const elements = new Map();
  const reg = (id, extra) => {
    const el = makeElement(id, extra);
    elements.set(id, el);
    return el;
  };

  const strokes = [];
  const texts = [];
  let nowMs = 1000;
  const octx = {
    setTransform() {},
    clearRect() {},
    strokeRect(x, y, w, h) {
      strokes.push({ x, y, w, h, line: octx.lineWidth });
    },
    fillRect() {},
    fillText(text) {
      texts.push(text);
    },
    measureText: (t) => ({ width: t.length * 7 }),
  };

  const screen = reg("screen");
  const overlay = reg("overlay", { getContext: () => octx });
  const stage = reg("stage", {
    clientWidth: opts.stageWidth ?? 1440,
    clientHeight: opts.stageHeight ?? 900,
  });
  const stageWrap = reg("stage-wrap", {
    clientWidth: opts.stageWrapWidth ?? 960,
  });
  reg("frame-meta-text");
  reg("probe-filter");
  reg("probe-prefixes");
  reg("probe-table");
  const probesBtn = reg("view-probes");
  const rawMatchesBtn = reg("raw-matches");
  reg("side-backdrop");
  reg("side-toggle");
  reg("side-hub");
  reg("ended-newest");
  reg("ended-close");
  reg("ended");
  reg("side-live");
  reg("side-recent");
  reg("side-watching-group");
  reg("side-watching");

  const modeBtns = ["off", "changed", "all"].map((m) => {
    const b = makeElement("mode-" + m, { dataset: { mode: m } });
    return b;
  });

  const wideToolbarBtn = reg("view-wide", { dataset: { viewAction: "wide" } });
  const wideStageBtn = makeElement("stage-wide", { dataset: { viewAction: "wide" } });
  wideStageBtn.classList.add("stage-btn");

  const fsToolbarBtn = reg("view-fullscreen", { dataset: { viewAction: "fullscreen" } });
  const fsStageBtn = makeElement("stage-fs", { dataset: { viewAction: "fullscreen" } });
  fsStageBtn.classList.add("stage-btn");

  let fsEl = null;
  let requestFsCalls = 0;
  let exitFsCalls = 0;

  if (opts.fullscreenSupported !== false) {
    stage.requestFullscreen = () => {
      requestFsCalls += 1;
      fsEl = stage;
      doc.dispatchEvent("fullscreenchange");
      return Promise.resolve();
    };
  }

  const docListeners = new Map();
  const doc = {
    body: makeElement("body"),
    documentElement: makeElement("html"),
    hidden: false,
    title: "GamePilot Watch",
    fullscreenEnabled: opts.fullscreenSupported !== false,
    get fullscreenElement() {
      return fsEl;
    },
    exitFullscreen() {
      exitFsCalls += 1;
      fsEl = null;
      doc.dispatchEvent("fullscreenchange");
      return Promise.resolve();
    },
    getElementById: (id) => elements.get(id) || null,
    querySelector: (sel) => {
      if (sel === 'meta[name="gamepilot-token"]') return { content: "" };
      return null;
    },
    querySelectorAll: (sel) => {
      if (sel === ".modes button") return modeBtns;
      if (sel === '[data-view-action="wide"]') return [wideToolbarBtn, wideStageBtn];
      if (sel === '[data-view-action="fullscreen"]') return [fsToolbarBtn, fsStageBtn];
      return [];
    },
    createElement: (tag) => makeElement(tag),
    addEventListener(type, fn) {
      if (!docListeners.has(type)) docListeners.set(type, []);
      docListeners.get(type).push(fn);
    },
    dispatchEvent(type, ev = {}) {
      for (const fn of docListeners.get(type) || []) fn(ev);
    },
  };

  const winListeners = new Map();
  const win = {
    innerWidth: opts.innerWidth ?? 1440,
    innerHeight: opts.innerHeight ?? 900,
    devicePixelRatio: 1,
    matchMedia: () => ({
      matches: !!opts.phone,
      addEventListener() {},
    }),
    addEventListener(type, fn) {
      if (!winListeners.has(type)) winListeners.set(type, []);
      winListeners.get(type).push(fn);
    },
    dispatchEvent(type, ev = {}) {
      for (const fn of winListeners.get(type) || []) fn(ev);
    },
  };

  const ctx = vm.createContext({
    window: win,
    document: doc,
    location: { search: "", hash: "", pathname: "/", origin: "http://127.0.0.1:47901", protocol: "http:", hostname: "127.0.0.1", port: "47901" },
    URLSearchParams,
    localStorage,
    performance: { now: () => nowMs },
    getComputedStyle: () => ({ getPropertyValue: () => "#ffcc00" }),
    requestAnimationFrame: (fn) => fn(),
    setTimeout: () => 0,
    clearTimeout: () => {},
    setInterval: () => 0,
    clearInterval: () => {},
    row: () => makeElement("tr"),
    duration: () => "0s",
  });

  for (const name of ["watch_state.js", "watch_view.js", "watch_frame.js", "watch_sidebar.js"]) {
    const code = fs.readFileSync(path.join(pageDir, name), "utf8");
    vm.runInContext(code, ctx, { filename: name });
  }
  vm.runInContext("initialSide(); layoutFrame();", ctx);

  return {
    ctx,
    doc,
    win,
    storage,
    screen,
    overlay,
    stage,
    stageWrap,
    probesBtn,
    rawMatchesBtn,
    wideToolbarBtn,
    wideStageBtn,
    fsToolbarBtn,
    fsStageBtn,
    strokes,
    texts,
    passTime(ms) {
      nowMs += ms;
    },
    getRequestFsCalls: () => requestFsCalls,
    getExitFsCalls: () => exitFsCalls,
    simulateEscapeFullscreen() {
      fsEl = null;
      doc.dispatchEvent("fullscreenchange");
    },
  };
}

test("watch.html wraps screen and overlay in #stage-frame and places #stage-controls inside #stage", () => {
  const html = fs.readFileSync(path.join(pageDir, "watch.html"), "utf8");
  assert.match(html, /<div id="stage">[\s\S]*?<div id="stage-frame">[\s\S]*?<img id="screen"[\s\S]*?<canvas id="overlay"><\/canvas>[\s\S]*?<\/div>[\s\S]*?<div id="stage-controls"/);
  assert.match(html, /data-view-action="wide"/);
  assert.match(html, /data-view-action="fullscreen"/);
});

test("fit-width toggle expands game window to full stage-wrap width preserving aspect ratio and toggles back", () => {
  const env = createWatchEnv({ stageWrapWidth: 960, innerHeight: 900 });
  // Switch 1920x1080 frame in default mode: min(960/1920, 630/1080) = 0.5 -> 960x540
  vm.runInContext("frameW = 1920; frameH = 1080; layoutFrame();", env.ctx);
  assert.equal(env.doc.body.classList.contains("view-wide"), false);
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.wideStageBtn.getAttribute("aria-pressed"), "false");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 960) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 540) < 0.01);

  // Toggle fit-width on (simulate stage-wrap widening to 1440px when sidebar becomes drawer)
  env.stageWrap.clientWidth = 1440;
  env.wideToolbarBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("view-wide"), true);
  assert.equal(env.storage.get("watch.view"), "wide");
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.wideStageBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.wideToolbarBtn.title, "Default view");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 1440) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 810) < 0.01);
  // Sidebar did not overwrite user's persisted desktop preference
  assert.equal(env.storage.has("watch.side"), false);

  // Toggle fit-width off via stage button
  env.stageWrap.clientWidth = 960;
  env.wideStageBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("view-wide"), false);
  assert.equal(env.storage.get("watch.view"), "default");
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.wideStageBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.wideToolbarBtn.title, "Fit to window width");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 960) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 540) < 0.01);
});

test("Probes button collapses the probe list in fit width and keeps the choice", () => {
  const css = fs.readFileSync(path.join(pageDir, "watch.css"), "utf8");
  assert.match(css, /body\.view-wide\.probes-hidden #probe-side \{ display: none; \}/);
  assert.match(css, /body\.view-wide #view-probes \{ display: inline-flex; \}/);
  // With the list hidden the plan follows the frame, before the run, on every width.
  const reordered = [...css.matchAll(/body\.view-wide\.probes-hidden main(\.has-counters)? \{\s*grid-template-areas: ([^;]+);/g)];
  assert.equal(reordered.length, 4);
  for (const [, , areas] of reordered) {
    const rows = [...areas.matchAll(/"([^"]+)"/g)].map((m) => m[1].split(/\s+/)[0]);
    assert.deepEqual(rows.slice(0, 3), ["frame", "plan", "run"]);
  }

  const env = createWatchEnv();
  assert.equal(env.doc.body.classList.contains("probes-hidden"), false);
  assert.equal(env.probesBtn.getAttribute("aria-pressed"), "true");

  env.probesBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("probes-hidden"), true);
  assert.equal(env.probesBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.probesBtn.title, "Show the probe list");
  assert.equal(env.storage.get("watch.probes"), "hidden");

  env.probesBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("probes-hidden"), false);
  assert.equal(env.storage.get("watch.probes"), "shown");

  const kept = createWatchEnv({ storage: { "watch.view": "wide", "watch.probes": "hidden" } });
  assert.equal(kept.doc.body.classList.contains("probes-hidden"), true);
  assert.equal(kept.probesBtn.getAttribute("aria-pressed"), "false");
});

// A frame with one blob probe: its blob is 100x50 at (960, 540).
function envWithBlob(opts) {
  const env = createWatchEnv(opts);
  vm.runInContext("frameW = 1920; frameH = 1080; layoutFrame();", env.ctx);
  vm.runInContext(
    `takeProbes([{id: "sv.overworld_pokemon", box: {x: 0, y: 0, w: 1, h: 1}, result: {kind: "core.find@1",
       blobs: [{filter: 0, x: 960, y: 540, w: 100, h: 50, fill: 0.5}]}}])`,
    env.ctx
  );
  return env;
}

// The blob's rectangle in one redraw, if it is drawn.
function drawnBlob(env) {
  const scale = vm.runInContext("scale", env.ctx);
  env.strokes.length = 0;
  vm.runInContext("drawOverlay();", env.ctx);
  return env.strokes.find((r) => Math.abs(r.w - (100 * scale + 4)) < 0.01);
}

test("Raw matches draws the blob probes' blobs, off until pressed, and keeps the choice", () => {
  const env = envWithBlob();
  assert.equal(env.rawMatchesBtn.getAttribute("aria-pressed"), "false");
  assert.equal(drawnBlob(env), undefined);

  env.rawMatchesBtn.dispatchEvent("click");
  assert.equal(env.rawMatchesBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.storage.get("watch.rawMatches"), "shown");
  const scale = vm.runInContext("scale", env.ctx);
  const blob = drawnBlob(env);
  assert.ok(blob, "the blob's rectangle is stroked");
  assert.ok(Math.abs(blob.x - (960 * scale - 2)) < 0.01);
  assert.ok(Math.abs(blob.y - (540 * scale - 2)) < 0.01);
  assert.equal(vm.runInContext('resultLabel({kind: "core.find@1", blobs: [{}, {}]})', env.ctx), "2 blobs");

  // Its own switch: the probe boxes' mode does not hide it.
  vm.runInContext('setMode("off");', env.ctx);
  assert.ok(drawnBlob(env));

  env.rawMatchesBtn.dispatchEvent("click");
  assert.equal(env.storage.get("watch.rawMatches"), "hidden");
  assert.equal(drawnBlob(env), undefined);

  assert.ok(drawnBlob(envWithBlob({ storage: { "watch.rawMatches": "shown" } })));
});

test("a hovered or pinned blob probe shows its blobs with Raw matches off", () => {
  const env = envWithBlob();
  vm.runInContext('hovered = "sv.overworld_pokemon";', env.ctx);
  assert.ok(drawnBlob(env));
  vm.runInContext('hovered = null; pinned = "sv.overworld_pokemon";', env.ctx);
  assert.ok(drawnBlob(env));
  vm.runInContext("pinned = null;", env.ctx);
  assert.equal(drawnBlob(env), undefined);
});

test("the program's boxes are drawn with their labels until hold_ms has passed", () => {
  const env = createWatchEnv();
  vm.runInContext('frameW = 1920; frameH = 1080; layoutFrame(); setMode("off");', env.ctx);
  const scale = vm.runInContext("scale", env.ctx);
  const drawn = (code) => {
    env.strokes.length = 0;
    env.texts.length = 0;
    vm.runInContext(code, env.ctx);
    return { boxes: [...env.strokes], labels: [...env.texts] };
  };
  const golden = JSON.parse(
    fs.readFileSync(path.join(pageDir, "../../../protocol/v1/84-watch_boxes.notification.json"), "utf8")
  ).params;
  env.ctx.sent = golden;

  // The marked one comes first in the message and is drawn last, thicker.
  const first = drawn("takeBoxes(sent);");
  assert.deepEqual(first.labels, ["Venomoth", "Girafarig"]);
  assert.ok(first.boxes[1].line > first.boxes[0].line);
  assert.ok(Math.abs(first.boxes[1].x - 0.41 * 1920 * scale) < 0.01);
  assert.ok(Math.abs(first.boxes[1].h - 0.09 * 1080 * scale) < 0.01);

  env.passTime(golden.hold_ms - 1);
  assert.equal(drawn("drawOverlay();").boxes.length, 2);
  env.passTime(1);
  assert.equal(drawn("drawOverlay();").boxes.length, 0);

  // Each message replaces the last one's; an empty one clears them.
  drawn("takeBoxes(sent);");
  assert.equal(drawn("takeBoxes({hold_ms: 600, items: [sent.items[1]]});").boxes.length, 1);
  assert.equal(drawn("takeBoxes({hold_ms: 600, items: []});").boxes.length, 0);

  // The timer clears them even when it fires before hold_ms is quite over.
  let fire;
  env.ctx.setTimeout = (fn) => {
    fire = fn;
    return 1;
  };
  assert.equal(drawn("takeBoxes(sent);").boxes.length, 2);
  env.passTime(golden.hold_ms - 1);
  env.strokes.length = 0;
  fire();
  assert.equal(env.strokes.length, 0);
});

test("fullscreen enters on #stage with letterboxing and syncs button state on Esc", () => {
  // 1920x1200 monitor displaying 1920x1080 game -> 1920x1080 centered
  const env = createWatchEnv({ stageWrapWidth: 800, stageWidth: 1920, stageHeight: 1200 });
  vm.runInContext("frameW = 1920; frameH = 1080; layoutFrame();", env.ctx);

  env.fsToolbarBtn.dispatchEvent("click");
  assert.equal(env.getRequestFsCalls(), 1);
  assert.equal(env.stage.classList.contains("is-fullscreen"), true);
  assert.equal(env.fsToolbarBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.fsStageBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.fsStageBtn.title, "Exit fullscreen (Esc)");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 1920) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 1080) < 0.01);

  // Escape exits fullscreen and returns to default mode
  env.simulateEscapeFullscreen();
  assert.equal(env.stage.classList.contains("is-fullscreen"), false);
  assert.equal(env.fsToolbarBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.fsStageBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.fsStageBtn.title, "Fullscreen");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 800) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 450) < 0.01);
});

test("entering fullscreen while in fit-width returns cleanly to fit-width on exit", () => {
  const env = createWatchEnv({
    storage: { "watch.view": "wide" },
    stageWrapWidth: 1440,
    stageWidth: 1920,
    stageHeight: 1080,
  });
  // GBA 240x160 (3:2) on 1920x1080 (16:9) fullscreen -> height-limited to 1620x1080
  vm.runInContext("frameW = 240; frameH = 160; layoutFrame();", env.ctx);
  assert.equal(env.doc.body.classList.contains("view-wide"), true);
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 1440) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 960) < 0.01);

  // Enter fullscreen
  env.fsStageBtn.dispatchEvent("click");
  assert.equal(env.stage.classList.contains("is-fullscreen"), true);
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 1620) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 1080) < 0.01);

  // Exit fullscreen via button -> returns to fit-width
  env.fsStageBtn.dispatchEvent("click");
  assert.equal(env.getExitFsCalls(), 1);
  assert.equal(env.stage.classList.contains("is-fullscreen"), false);
  assert.equal(env.doc.body.classList.contains("view-wide"), true);
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "true");
  assert.ok(Math.abs(parseFloat(env.screen.style.width) - 1440) < 0.01);
  assert.ok(Math.abs(parseFloat(env.screen.style.height) - 960) < 0.01);
});

test("fullscreen buttons hide when Fullscreen API is unavailable", () => {
  const env = createWatchEnv({ fullscreenSupported: false });
  assert.equal(env.fsToolbarBtn.hidden, true);
  assert.equal(env.fsStageBtn.hidden, true);
  assert.equal(env.wideToolbarBtn.hidden, false);
});

// The hub's finished-run page: run_record.js ($), watch_view.js, run_frames.js.
function createRunEnv(opts = {}) {
  const storage = new Map(Object.entries(opts.storage || {}));
  const localStorage = {
    getItem: (k) => (storage.has(k) ? storage.get(k) : null),
    setItem: (k, v) => storage.set(k, String(v)),
  };
  const elements = new Map();
  const reg = (id, extra) => {
    const el = makeElement(id, extra);
    elements.set(id, el);
    return el;
  };
  for (const id of ["frame", "scrub", "scrub-time", "scrub-step", "prev", "next",
                    "prev-step", "next-step", "to-failure", "view-modes"]) {
    reg(id);
  }
  const stage = reg("stage");
  const wideToolbarBtn = makeElement("view-wide", { dataset: { viewAction: "wide" } });
  const wideStageBtn = makeElement("stage-wide", { dataset: { viewAction: "wide" } });
  wideStageBtn.classList.add("stage-btn");
  const fsToolbarBtn = makeElement("view-fullscreen", { dataset: { viewAction: "fullscreen" } });
  const fsStageBtn = makeElement("stage-fs", { dataset: { viewAction: "fullscreen" } });
  fsStageBtn.classList.add("stage-btn");

  let fsEl = null;
  let requestFsCalls = 0;
  const docListeners = new Map();
  const doc = {
    body: makeElement("body"),
    fullscreenEnabled: opts.fullscreenSupported !== false,
    get fullscreenElement() {
      return fsEl;
    },
    exitFullscreen() {
      fsEl = null;
      doc.dispatchEvent("fullscreenchange");
      return Promise.resolve();
    },
    getElementById: (id) => elements.get(id) || null,
    querySelectorAll: (sel) => {
      if (sel === '[data-view-action="wide"]') return [wideToolbarBtn, wideStageBtn];
      if (sel === '[data-view-action="fullscreen"]') return [fsToolbarBtn, fsStageBtn];
      return [];
    },
    createElement: (tag) => makeElement(tag),
    addEventListener(type, fn) {
      if (!docListeners.has(type)) docListeners.set(type, []);
      docListeners.get(type).push(fn);
    },
    dispatchEvent(type, ev = {}) {
      for (const fn of docListeners.get(type) || []) fn(ev);
    },
  };
  if (opts.fullscreenSupported !== false) {
    stage.requestFullscreen = () => {
      requestFsCalls += 1;
      fsEl = stage;
      doc.dispatchEvent("fullscreenchange");
      return Promise.resolve();
    };
  }
  const ctx = vm.createContext({
    window: { addEventListener() {} },
    document: doc,
    localStorage,
    requestAnimationFrame: (fn) => fn(),
  });
  for (const name of ["run_record.js", "watch_view.js", "run_frames.js"]) {
    const code = fs.readFileSync(path.join(pageDir, name), "utf8");
    vm.runInContext(code, ctx, { filename: name });
  }
  return {
    doc,
    storage,
    stage,
    wideToolbarBtn,
    wideStageBtn,
    fsToolbarBtn,
    fsStageBtn,
    getRequestFsCalls: () => requestFsCalls,
    simulateEscapeFullscreen() {
      fsEl = null;
      doc.dispatchEvent("fullscreenchange");
    },
  };
}

test("run.html puts #frame and #stage-controls in #stage and loads the shared view code", () => {
  const html = fs.readFileSync(path.join(pageDir, "run.html"), "utf8");
  assert.match(html, /<div id="stage">\s*<img id="frame"[\s\S]*?<div id="stage-controls"/);
  assert.match(html, /<span id="view-modes" class="view-modes"[\s\S]*?data-view-action="wide"[\s\S]*?data-view-action="fullscreen"/);
  assert.match(html, /<link rel="stylesheet" href="watch_view.css">/);
  assert.match(html, /<script src="watch_view.js"><\/script>[\s\S]*<script src="run_frames.js"><\/script>/);
});

test("run page: fit-width toggles body.view-wide from either button and keeps the choice", () => {
  const env = createRunEnv();
  assert.equal(env.doc.body.classList.contains("view-wide"), false);
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "false");

  env.wideStageBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("view-wide"), true);
  assert.equal(env.storage.get("watch.view"), "wide");
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.wideStageBtn.getAttribute("aria-label"), "Default view");

  env.wideToolbarBtn.dispatchEvent("click");
  assert.equal(env.doc.body.classList.contains("view-wide"), false);
  assert.equal(env.storage.get("watch.view"), "default");
  assert.equal(env.wideStageBtn.getAttribute("aria-pressed"), "false");
});

test("run page: opens in fit width when the watch page left it so", () => {
  const env = createRunEnv({ storage: { "watch.view": "wide" } });
  assert.equal(env.doc.body.classList.contains("view-wide"), true);
  assert.equal(env.wideToolbarBtn.getAttribute("aria-pressed"), "true");
});

test("run page: fullscreen goes on #stage and Esc syncs the buttons back", () => {
  const env = createRunEnv();
  env.fsToolbarBtn.dispatchEvent("click");
  assert.equal(env.getRequestFsCalls(), 1);
  assert.equal(env.stage.classList.contains("is-fullscreen"), true);
  assert.equal(env.fsStageBtn.getAttribute("aria-pressed"), "true");
  assert.equal(env.fsStageBtn.title, "Exit fullscreen (Esc)");

  env.simulateEscapeFullscreen();
  assert.equal(env.stage.classList.contains("is-fullscreen"), false);
  assert.equal(env.fsToolbarBtn.getAttribute("aria-pressed"), "false");
  assert.equal(env.fsToolbarBtn.title, "Fullscreen");
});

test("run page: fullscreen buttons hide when Fullscreen API is unavailable", () => {
  const env = createRunEnv({ fullscreenSupported: false });
  assert.equal(env.fsToolbarBtn.hidden, true);
  assert.equal(env.fsStageBtn.hidden, true);
  assert.equal(env.wideToolbarBtn.hidden, false);
});

// A series' page (watch_run.js) that keeps what it draws: `draw(series)` draws a
// record, `rows()` gives the queue list's rows as [class, their texts].
function createSeriesPage() {
  const elements = new Map();
  const keepChildren = (el) => {
    el.children = [];
    el.append = (...nodes) => el.children.push(...nodes);
    el.replaceChildren = (...nodes) => { el.children = nodes; };
    return el;
  };
  const byId = (id) => {
    if (!elements.has(id)) elements.set(id, keepChildren(makeElement(id)));
    return elements.get(id);
  };
  const ctx = vm.createContext({
    document: {
      getElementById: byId,
      querySelector: () => ({ content: "" }),
      createElement: (tag) => keepChildren(makeElement(tag)),
    },
    location: { search: "", hash: "", pathname: "/series/q-9/" },
    URLSearchParams,
    setInterval: () => 0,
    setTimeout: () => 0,
    duration: () => "0s",
    resetAttemptForCheckpoint() {},
    updateAttemptFromStructured() {},
  });
  for (const name of ["watch_state.js", "watch_plan.js", "watch_run.js"]) {
    vm.runInContext(fs.readFileSync(path.join(pageDir, name), "utf8"), ctx, { filename: name });
  }
  const text = (node) =>
    typeof node === "string" ? node : node.textContent + (node.children || []).map(text).join("|");
  return {
    list: byId("seq-list"),
    banner: () => text(byId("seq-banner")),
    title: () => ctx.document.title,
    rows: () => byId("seq-list").children.map((li) => [li.className, text(li)]),
    draw(series) {
      ctx.drawn = series;
      vm.runInContext("lastSeries = drawn; renderSeries();", ctx);
    },
  };
}

const listedStep = (title, state, tries) => ({ title, checkpoint: "05-" + title, state, tries, budget: 8 });

const queueSeries = (more = {}, sequence = {}) => ({
  series: "q-9", from: "05-egg", to: "05-egg", mode: "testing", program: "p", started_ms: 0,
  result: "running", checkpoints: [{ id: "05-egg", state: "current", started_ms: 0, runs: [] }],
  sequence: {
    title: "Dex: egg", step: 9, total_steps: 4, iteration: 1, total_iterations: 1, program: "p", options: {},
    listed: [listedStep("seel", "done", 2), listedStep("abra", "out_of_tries", 8),
             listedStep("egg", "running", 1), listedStep("ponyta", "waiting", 0)],
    ...sequence,
  },
  ...more,
});

test("a queue's run shows the queue's whole list, and its place in it", () => {
  const page = createSeriesPage();
  page.draw(queueSeries());
  assert.equal(page.list.hidden, false);
  assert.deepEqual(page.rows(), [
    ["done", "✓|seel|05-seel|done · 2 of 8 tries"],
    ["failed", "✗|abra|05-abra|out of tries · 8 of 8 tries"],
    ["current", "▶|egg|05-egg|running · 1 of 8 tries"],
    ["pending", "4|ponyta|05-ponyta|waiting · 0 of 8 tries"],
  ]);
  assert.equal(page.banner(), "Step 3 of 4: p|Dex: egg");
  assert.match(page.title(), /^\[3\/4\] /);
});

test("the running step of an ended series shows how the series ended", () => {
  for (const [result, cls, words] of [["pass", "done", "passed"], ["fail", "failed", "failed"]]) {
    const page = createSeriesPage();
    page.draw(queueSeries());
    page.draw(queueSeries({ result, ended_ms: 1000 }));
    const [rowClass, row] = page.rows()[2];
    assert.equal(rowClass, cls);
    assert.match(row, new RegExp("\\|" + words + " · 1 of 8 tries$"));
  }
});

test("a poll with the same list keeps its scroll", () => {
  const page = createSeriesPage();
  page.draw(queueSeries());
  page.list.scrollTop = 77;
  page.draw(queueSeries());
  assert.equal(page.list.scrollTop, 77);
});

test("a record without a list shows only its banner", () => {
  const page = createSeriesPage();
  page.draw(queueSeries({}, { listed: undefined, step: 2 }));
  assert.equal(page.list.hidden, true);
  assert.deepEqual(page.rows(), []);
  assert.equal(page.banner(), "Step 2 of 4: p|iteration 1 of 1 · Dex: egg");
});

// A page of the hub with only the sidebar's code, to see where it moves.
function createSidebarPage(pathname, { search = "", hash = "" } = {}) {
  const moves = [];
  const elements = new Map();
  const byId = (id) => {
    if (!elements.has(id)) elements.set(id, makeElement(id));
    return elements.get(id);
  };
  const seriesMatch = pathname.match(/^(.*)\/series\/([^/]+)\/$/);
  const ctx = vm.createContext({
    $: byId,
    URLSearchParams,
    viaSeries: seriesMatch,
    SERIES_ID: seriesMatch ? decodeURIComponent(seriesMatch[2]) : null,
    document: { hidden: true, title: "", body: makeElement("body") },
    window: { matchMedia: () => ({ matches: false, addEventListener() {} }) },
    localStorage: { getItem: () => null, setItem() {} },
    location: {
      pathname, search, hash, origin: "http://hub", protocol: "http:", hostname: "hub", port: "47901",
      replace: (url) => moves.push(url),
    },
    setTimeout() {},
    layoutFrame() {},
  });
  const name = "watch_sidebar.js";
  vm.runInContext(fs.readFileSync(path.join(pageDir, name), "utf8"), ctx, { filename: name });
  return {
    moves,
    poll(live, series) {
      Object.assign(ctx, { live, series });
      vm.runInContext("SERIES_ID ? followConsole(live, series) : checkEnded(live, []);", ctx);
    },
  };
}

const liveRun = (series, port) => ({ run: series + "-run", series, port, backend: "switch" });

test("a series' page moves to the next series on its console", () => {
  const page = createSidebarPage("/series/egg/", { search: "?token=old&ui=5" });
  page.poll([liveRun("egg", 47921), liveRun("story", 47911)], [{ series: "egg" }, { series: "story" }]);
  page.poll([liveRun("story", 47911)], [{ series: "egg" }, { series: "story" }]);   // between runs
  page.poll([liveRun("story", 47911), liveRun(undefined, 47921)], [{ series: "story" }]);   // bring-up
  assert.deepEqual(page.moves, []);
  page.poll([liveRun("story", 47911), liveRun("safari", 47921)], [{ series: "story" }, { series: "safari" }]);
  assert.deepEqual(page.moves, ["http://hub/series/safari/?ui=5#port=47921"]);
});

test("a series opened after its end stays", () => {
  const page = createSidebarPage("/series/egg/");
  page.poll([liveRun("safari", 47921)], [{ series: "safari" }]);
  assert.deepEqual(page.moves, []);
});

test("a run's page hands its port to its series' page, which moves on", () => {
  const run = createSidebarPage("/runs/egg-run/");
  run.poll([liveRun("egg", 47921)], []);
  run.poll([], []);
  assert.deepEqual(run.moves, ["http://hub/series/egg/#port=47921"]);
  const series = createSidebarPage("/series/egg/", { hash: "#port=47921" });
  series.poll([liveRun("safari", 47921)], [{ series: "safari" }]);
  assert.deepEqual(series.moves, ["http://hub/series/safari/#port=47921"]);
});

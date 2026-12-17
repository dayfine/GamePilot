#!/usr/bin/env node
// Unit tests for the Fit width (Theater) and Fullscreen view modes
// (daemon/watch/page/watch_view.js) on the live watch page
// ({watch.html,watch.css,watch_frame.js,watch_sidebar.js}) and the hub's
// finished-run page ({run.html,run.css,run_frames.js}), using Node's built-in
// node:test and vm (zero npm packages).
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
  const octx = {
    setTransform() {},
    clearRect() {},
    strokeRect(x, y, w, h) {
      strokes.push({ x, y, w, h });
    },
    fillRect() {},
    fillText() {},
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
    location: { search: "", pathname: "/", origin: "http://127.0.0.1:47901", protocol: "http:", hostname: "127.0.0.1", port: "47901" },
    URLSearchParams,
    localStorage,
    performance: { now: () => 1000 },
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
    wideToolbarBtn,
    wideStageBtn,
    fsToolbarBtn,
    fsStageBtn,
    strokes,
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

test("a blob probe's blobs are drawn on the frame at the displayed scale", () => {
  const env = createWatchEnv();
  vm.runInContext("frameW = 1920; frameH = 1080; layoutFrame();", env.ctx);
  const scale = vm.runInContext("scale", env.ctx);
  env.strokes.length = 0;
  vm.runInContext(
    `takeProbes([{id: "sv.overworld_pokemon", box: {x: 0, y: 0, w: 1, h: 1}, result: {kind: "core.find@1",
       blobs: [{filter: 0, x: 960, y: 540, w: 100, h: 50, fill: 0.5}]}}])`,
    env.ctx
  );
  const blob = env.strokes.find((r) => Math.abs(r.w - (100 * scale + 4)) < 0.01);
  assert.ok(blob, "the blob's rectangle is stroked");
  assert.ok(Math.abs(blob.x - (960 * scale - 2)) < 0.01);
  assert.ok(Math.abs(blob.y - (540 * scale - 2)) < 0.01);
  assert.equal(vm.runInContext('resultLabel({kind: "core.find@1", blobs: [{}, {}]})', env.ctx), "2 blobs");
});

test("a raced find's blobs are drawn beside probes with no result yet", () => {
  const env = createWatchEnv();
  vm.runInContext("frameW = 1920; frameH = 1080; layoutFrame();", env.ctx);
  const scale = vm.runInContext("scale", env.ctx);
  env.strokes.length = 0;
  vm.runInContext(
    `takeProbes([
       {id: "sv.battle_menu.0", kind: "core.color_stats@1", box: {x: 0.9, y: 0.6, w: 0.05, h: 0.03}},
       {id: "flow", kind: "core.motion_flow@1", box: {x: 0, y: 0, w: 1, h: 0.2}},
       {id: "sv.meadow_pokemon", kind: "core.find@1", box: {x: 0, y: 0, w: 1, h: 1},
        result: {kind: "core.find@1", blobs: [{filter: 0, x: 1845, y: 838, w: 54, h: 60, fill: 0.2}]}}])`,
    env.ctx
  );
  const blob = env.strokes.find((r) => Math.abs(r.w - (54 * scale + 4)) < 0.01);
  assert.ok(blob, "the herd's blob is stroked");
  assert.ok(Math.abs(blob.x - (1845 * scale - 2)) < 0.01);
  assert.ok(Math.abs(blob.y - (838 * scale - 2)) < 0.01);
});

test("a blob in game pixels lands on the picture inside a capture's side bars", () => {
  const env = createWatchEnv();
  vm.runInContext(
    `info = {backend: {width: 1920, height: 1080, game_size: {width: 240, height: 160},
       viewport: {x: 180 / 1920, y: 5 / 1080, w: 1560 / 1920, h: 1040 / 1080}}};
     frameW = 1920; frameH = 1080; layoutFrame();`,
    env.ctx
  );
  const scale = vm.runInContext("scale", env.ctx);
  env.strokes.length = 0;
  vm.runInContext(
    `takeProbes([{id: "frlg.find", kind: "core.find@1", box: {x: 0, y: 0, w: 1, h: 1},
       result: {kind: "core.find@1", blobs: [{filter: 0, x: 100, y: 40, w: 10, h: 20, fill: 0.5}]}}])`,
    env.ctx
  );
  const blob = env.strokes.find((r) => Math.abs(r.w - (65 * scale + 4)) < 0.01);
  assert.ok(blob, "the blob is 6.5 frame pixels per game pixel");
  assert.ok(Math.abs(blob.x - ((180 + 650) * scale - 2)) < 0.01);
  assert.ok(Math.abs(blob.y - ((5 + 260) * scale - 2)) < 0.01);
  assert.ok(Math.abs(blob.h - (130 * scale + 4)) < 0.01);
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

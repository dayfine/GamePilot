"use strict";

// --- Game window view: fit width (theater) and fullscreen ------------------------
//
// Shared by the live watch page (watch.html) and the hub's finished-run page
// (run.html). Each page has a #stage holding its frame and buttons marked
// data-view-action="wide" or "fullscreen" (a toolbar's and the stage's own);
// fit width puts "view-wide" on <body> for the page's CSS and is kept in
// localStorage ("watch.view", one choice for both pages); fullscreen is the
// Fullscreen API on #stage. The page calls initViewModes with its relayout,
// run after either changes. Needs $ (watch_state.js or run_record.js).

let viewWide = false;
try { viewWide = localStorage.getItem("watch.view") === "wide"; } catch (e) {}
let viewChanged = () => {};    // the page's relayout, from initViewModes

function fullscreenElement() {
  return document.fullscreenElement || document.webkitFullscreenElement || null;
}

function isFullscreen() {
  return fullscreenElement() === $("stage");
}

function fullscreenSupported() {
  const stage = $("stage");
  if (!stage) return false;
  const enabled = document.fullscreenEnabled !== undefined
    ? document.fullscreenEnabled
    : document.webkitFullscreenEnabled !== undefined
      ? document.webkitFullscreenEnabled
      : true;
  return !!enabled && !!(stage.requestFullscreen || stage.webkitRequestFullscreen);
}

function syncViewButtons() {
  const fs = isFullscreen();
  const fsSupported = fullscreenSupported();
  const wideTip = viewWide ? "Default view" : "Fit to window width";
  for (const b of document.querySelectorAll('[data-view-action="wide"]')) {
    b.setAttribute("aria-pressed", String(viewWide));
    b.title = wideTip;
    if (b.classList.contains("stage-btn")) b.setAttribute("aria-label", wideTip);
  }
  const fsTip = fs ? "Exit fullscreen (Esc)" : "Fullscreen";
  for (const b of document.querySelectorAll('[data-view-action="fullscreen"]')) {
    b.hidden = !fsSupported;
    b.setAttribute("aria-pressed", String(fs));
    b.title = fsTip;
    if (b.classList.contains("stage-btn")) b.setAttribute("aria-label", fsTip);
  }
}

function setViewWide(wide, keep) {
  viewWide = !!wide;
  document.body.classList.toggle("view-wide", viewWide);
  if (keep) {
    try { localStorage.setItem("watch.view", viewWide ? "wide" : "default"); } catch (e) {}
  }
  syncViewButtons();
  if (typeof initialSide === "function") initialSide();
  viewChanged();
}

function toggleFullscreen() {
  const stage = $("stage");
  if (!stage || !fullscreenSupported()) return;
  if (isFullscreen()) {
    const exit = document.exitFullscreen || document.webkitExitFullscreen;
    if (exit) {
      const res = exit.call(document);
      if (res && typeof res.catch === "function") res.catch(() => {});
    }
  } else {
    const req = stage.requestFullscreen || stage.webkitRequestFullscreen;
    if (req) {
      const res = req.call(stage);
      if (res && typeof res.catch === "function") res.catch(() => {});
    }
  }
}

function onFullscreenChange() {
  const fs = isFullscreen();
  $("stage").classList.toggle("is-fullscreen", fs);
  syncViewButtons();
  viewChanged();
  if (typeof requestAnimationFrame === "function") requestAnimationFrame(viewChanged);
}

// Wires the view buttons and fullscreen events; `changed` relays the page out
// after a view change.
function initViewModes(changed) {
  viewChanged = changed;
  for (const b of document.querySelectorAll('[data-view-action="wide"]')) {
    b.addEventListener("click", () => setViewWide(!viewWide, true));
  }
  for (const b of document.querySelectorAll('[data-view-action="fullscreen"]')) {
    b.addEventListener("click", toggleFullscreen);
  }
  document.addEventListener("fullscreenchange", onFullscreenChange);
  document.addEventListener("webkitfullscreenchange", onFullscreenChange);
  document.body.classList.toggle("view-wide", viewWide);
  syncViewButtons();
}

"use strict";

// --- Run: the chain of checkpoints -------------------------------------------
//
// `run` comes at the start and the end of each run of a checkpoint (each run
// has its own daemon, so the stream reconnects in between). Each checkpoint's
// last plan stays here, so a finished one's events can be shown again.

const plans = new Map();   // checkpoint id -> its last plan
let lastRun = null;
let runAt = 0;             // when lastRun came (Date.now())
let pastId = null;         // the finished checkpoint shown below the chain

function elapsed(c) {
  return c.elapsed_ms + (c.state === "current" ? Date.now() - runAt : 0);
}

function renderRun() {
  const run = lastRun;
  if (!run) return;
  const cur = run.checkpoints.find((c) => c.state === "current");
  const total = cur ? Date.now() - run.started_ms : runAt - run.started_ms;
  const meta = $("run-meta");
  meta.replaceChildren(el("b", "", run.mode), " · ");
  if (cur) {
    meta.append(el("b", "", cur.id), " trial " + run.trial + " of " + run.trials + " · " +
                run.passes + " passed, " + run.fails + " failed · ");
  } else {
    const failed = run.checkpoints.find((c) => c.state === "failed");
    meta.append(el("b", "", failed ? "stopped at " + failed.id : "chain done"), " · ");
  }
  meta.append("total " + duration(total));
  const chain = $("chain");
  chain.replaceChildren();
  for (const c of run.checkpoints) {
    const finished = c.state === "passed" || c.state === "failed";
    const open = finished && plans.has(c.id);
    const chip = el(open ? "button" : "span", "chip " + c.state + (open ? " open" : "") +
                    (c.id === pastId ? " shown" : ""));
    if (open) chip.type = "button";
    chip.title = open ? "Show " + c.id + "'s events at its end" : c.state;
    chip.append((MARKS[c.state] ? MARKS[c.state] + " " : "") + c.id);
    let note = "";
    if (c.state === "current") {
      note = run.trial + "/" + run.trials + ", " + run.passes + " pass" +
             (run.passes === 1 ? "" : "es") + " · " + duration(elapsed(c));
    } else if (finished) {
      note = duration(elapsed(c));
    }
    if (note) chip.append(el("span", "t", note));
    if (open) chip.addEventListener("click", () => showPast(c.id === pastId ? null : c.id));
    const li = el("li");
    li.append(chip);
    chain.append(li);
  }
}

function showPast(id) {
  pastId = id;
  $("past").hidden = !id;
  if (id) {
    const plan = plans.get(id);
    const state = chainCheckpoints().find((c) => c.id === id);
    $("past-title").textContent = id + " · " + (state ? state.state : "") + " · its events at its end";
    renderEvents($("past-plan"), plan, false);
  }
  renderChain();
}
$("past-close").addEventListener("click", () => showPast(null));

// --- Run: a checkpoint series ------------------------------------------------
//
// On a series' page the Run card is the series' record (the runner's
// Series_record, through the hub's series.json): the program and range, every
// checkpoint in order with its state, its runs (run n, attempt, result) and
// its time, the current one marked. A finished checkpoint shows its events
// from this page's memory, or opens its last run's record.

const SERIES_POLL_MS = 2000;
let lastSeries = null;

function chainCheckpoints() {
  return SERIES_ID ? (lastSeries ? lastSeries.checkpoints : []) : (lastRun ? lastRun.checkpoints : []);
}

function renderChain() {
  if (SERIES_ID) renderSeries(); else renderRun();
}

// A checkpoint's time: from its first run's start to its end, or to now.
function checkpointMs(c) {
  if (c.started_ms == null) return null;
  return (c.ended_ms != null ? c.ended_ms : Date.now()) - c.started_ms;
}

// "2 runs, 1 retry": only when the runner made more than one.
function runsNote(c) {
  const runs = new Set(c.runs.map((r) => r.n)).size;
  const retries = c.runs.filter((r) => r.attempt > 1).length;
  const parts = [];
  if (runs > 1) parts.push(runs + " runs");
  if (retries) parts.push(retries + (retries === 1 ? " retry" : " retries"));
  return parts.join(", ");
}

// Each run on its own line: "run 1 attempt 2: fail at #3 talk: no_text".
function runsTitle(c) {
  return [c.state, ...c.runs.map((r) => "run " + r.n + (r.attempt > 1 ? " attempt " + r.attempt : "") +
    ": " + (r.result === "running" ? "running" : r.result +
      (r.at ? " at " + r.at : "") + (r.reason ? ": " + r.reason : "")))].join("\n");
}

// The program's options the series was given, "item=master-ball withdraw=50 · ";
// "" for none (run.json and the series record leave them out).
function optionsText(series) {
  const pairs = Object.entries(series.options || {}).map(([k, v]) => k + "=" + v);
  return pairs.length ? pairs.join(" ") + " · " : "";
}

function seriesMeta(series) {
  const meta = $("run-meta");
  const cps = series.checkpoints;
  const cur = cps.findIndex((c) => c.state === "current");
  meta.replaceChildren(el("b", "", series.program_name || series.program || "series"),
    " · " + series.from + " → " + series.to + " · " + series.mode + " · " + optionsText(series));
  if (series.result === "running" && cur >= 0) {
    meta.append(el("b", "", cps[cur].id), " (" + (cur + 1) + " of " + cps.length + ")" +
                (series.run ? "" : " · between runs") + " · ");
  } else if (series.result === "running") {
    meta.append("starting · ");
  } else {
    const failed = cps.find((c) => c.state === "failed");
    meta.append(el("b", "", series.result === "pass" ? "series passed" :
                "stopped at " + (failed ? failed.id : "?")), " · ");
  }
  const end = series.ended_ms != null ? series.ended_ms : Date.now();
  meta.append("total " + duration(end - series.started_ms));
}

function seriesChip(c) {
  const finished = c.state === "passed" || c.state === "failed";
  const shows = finished && plans.has(c.id);
  const last = c.runs.length ? c.runs[c.runs.length - 1] : null;
  const record = finished && !shows && last;
  const chip = el(shows ? "button" : record ? "a" : "span", "chip " + c.state +
                  (shows || record ? " open" : "") + (c.id === pastId ? " shown" : ""));
  if (shows) {
    chip.type = "button";
    chip.addEventListener("click", () => showPast(c.id === pastId ? null : c.id));
  }
  if (record) chip.href = runPath(last.run);
  chip.title = runsTitle(c) + (shows ? "\nShow its events at its end" : record ? "\nOpen its last run's record" : "");
  chip.append((MARKS[c.state] ? MARKS[c.state] + " " : "") + c.id);
  const ms = checkpointMs(c);
  const note = [runsNote(c), c.state === "current" && last && last.attempt > 1 ? "attempt " + last.attempt : "",
                ms != null && c.state !== "pending" ? duration(ms) : ""].filter((x) => x).join(" · ");
  if (note) chip.append(el("span", "t", note));
  return chip;
}

// Which step this series is: its place in the queue's list when the record has
// one (a queue counts its runs in `step`, retries included).
function sequenceStep(seq) {
  const at = (seq.listed || []).findIndex((s) => s.state === "running");
  return at >= 0 ? at + 1 : seq.step;
}

const LISTED = {   // a listed step's state -> [its row's class, its words]
  done: ["done", "done"],
  running: ["current", "running"],
  waiting: ["pending", "waiting"],
  out_of_tries: ["failed", "out of tries"],
  passed: ["done", "passed"],
  failed: ["failed", "failed"],
};
let listedShown = "";      // the list drawn, so a poll keeps its scroll

// The queue's whole list, as it stood when this series started; its running
// step shows how the series ended once it has.
function renderSequenceList(series) {
  const seq = series.sequence;
  const steps = ((seq && seq.listed) || []).map((s) =>
    s.state !== "running" || series.result === "running" ? s :
      {...s, state: series.result === "pass" ? "passed" : "failed"});
  const list = $("seq-list");
  const key = JSON.stringify(steps);
  list.hidden = !steps.length;
  if (key === listedShown) return;
  listedShown = key;
  let here = null;
  list.replaceChildren(...steps.map((s, i) => {
    const [cls, words] = LISTED[s.state] || LISTED.waiting;
    const li = el("li", cls);
    const what = el("span");
    what.append(el("span", "title", s.title), el("span", "cp", s.checkpoint));
    li.append(el("span", "mark", MARKS[cls] || String(i + 1)), what,
      el("span", "state", words + " · " + s.tries + " of " + s.budget + (s.budget === 1 ? " try" : " tries")));
    if (i + 1 === sequenceStep(seq)) here = li;
    return li;
  }));
  if (here) list.scrollTop = here.offsetTop - (list.clientHeight - here.offsetHeight) / 2;
}

function renderSequenceBanner(seq) {
  const banner = $("seq-banner");
  if (!banner) return;
  if (!seq) {
    banner.hidden = true;
    banner.replaceChildren();
    return;
  }
  const optPairs = Object.entries(seq.options || {}).map(([k, v]) => k + "=" + v);
  const optText = optPairs.length ? " (" + optPairs.join(", ") + ")" : "";
  banner.hidden = false;
  banner.replaceChildren(
    el("span", "seq-step", "Step " + sequenceStep(seq) + " of " + seq.total_steps + ": " + seq.program + optText),
    el("span", "seq-meta",
       [seq.listed ? "" : "iteration " + seq.iteration + " of " + seq.total_iterations,
        seq.title].filter((x) => x).join(" · ")));
}

function renderSeries() {
  const series = lastSeries;
  if (!series) return;
  renderSequenceBanner(series.sequence || null);
  renderSequenceList(series);
  seriesMeta(series);
  const chain = $("chain");
  chain.replaceChildren(...series.checkpoints.map((c) => {
    const li = el("li");
    li.append(seriesChip(c));
    return li;
  }));
  const cur = series.checkpoints.find((c) => c.state === "current");
  if (cur) {
    resetAttemptForCheckpoint(cur.id);
    const last = cur.runs.length ? cur.runs[cur.runs.length - 1] : null;
    if (last && last.attempt > 1) updateAttemptFromStructured(last.attempt, null);
  }
  const seqPrefix = series.sequence ?
    "[" + sequenceStep(series.sequence) + "/" + series.sequence.total_steps + "] " : "";
  document.title = seqPrefix + (series.program_name || series.program || "series") + " " + series.from +
    " → " + series.to + " · GamePilot Watch";
}

// --- A finished series' record ---------------------------------------------
//
// A series that ended has no daemon left to stream its log: a page opened
// then (or sent here when its run's page ended) reads each run's record
// through the hub instead (/runs/NAME/files/: watch_log.jsonl, else
// story.log; watch_plan.json, so a checkpoint's chip shows its events and the
// Plan panel the last one's; and run.json's kept_frames, the frames the run
// kept for good, such as a shiny's), in run order. A page that followed the series live keeps the log
// and plans it was sent and adds the kept frames.

// The story lines of a run's watch_log.jsonl (one {line, unix_ms} a line),
// else of its story.log.
function recordLines(watchLog, storyLog) {
  const lines = [];
  for (const text of watchLog.split("\n")) {
    try {
      const line = text.trim() ? JSON.parse(text).line : null;
      if (typeof line === "string") lines.push(line);
    } catch (e) {}
  }
  return lines.length ? lines : storyLog.split("\n").filter((l) => l !== "");
}

async function readRunRecord(run) {
  const files = runPath(run) + "files/";
  const text = (name) => fetch(files + name, {cache: "no-store"})
    .then((r) => (r.ok ? r.text() : "")).catch(() => "");
  const [watchLog, storyLog, plan, record] = await Promise.all([
    text("watch_log.jsonl"), text("story.log"),
    getJson(files + "watch_plan.json").catch(() => null),
    getJson(files + "run.json").catch(() => null)]);
  const kept = record && Array.isArray(record.kept_frames) ? record.kept_frames : [];
  return {run, lines: recordLines(watchLog, storyLog), plan, kept: kept.map((name) => files + name)};
}

function showKeptFrames(urls) {
  const box = $("kept-frames");
  box.replaceChildren(...urls.map((url) => {
    const name = decodeURIComponent(url.slice(url.lastIndexOf("/") + 1));
    const link = el("a");
    link.href = url;
    link.target = "_blank";
    const img = el("img");
    img.src = url;
    img.alt = name;
    img.loading = "lazy";
    link.append(img, el("span", "", name));
    return link;
  }));
  box.hidden = !urls.length;
}

async function showSeriesRecord(series) {
  const sawLog = logEntries.length > 0;
  const runs = series.checkpoints.flatMap((c) => c.runs.map((r) => r.run));
  const records = await Promise.all(runs.map(readRunRecord));
  for (const r of records) {
    if (!sawLog && records.length > 1) addLog("[Watch] " + r.run + " (its record)");
    if (!sawLog) r.lines.forEach(addLog);
    if (r.plan && r.plan.checkpoint && !plans.has(r.plan.checkpoint)) plans.set(r.plan.checkpoint, r.plan);
  }
  if (!sawLog && !records.some((r) => r.lines.length)) addLog("[Watch] this series' runs left no log");
  const lastWithPlan = records.filter((r) => r.plan && r.plan.checkpoint).pop();
  if (!lastPlan && lastWithPlan) {
    lastPlan = lastWithPlan.plan;
    renderPlan();
  }
  showKeptFrames(records.flatMap((r) => r.kept));
  renderChain();
}

// The series ended: say so, stop the frame and Stop.
function showSeriesEnded(series) {
  if (endedShown) return;
  endedShown = true;
  showSeriesRecord(series);
  const failed = series.checkpoints.find((c) => c.state === "failed");
  $("ended-text").textContent = "This series has ended: " +
    (series.result === "pass" ? "every checkpoint passed." : "stopped" + (failed ? " at " + failed.id : "") + ".");
  $("ended-record").hidden = true;
  $("ended").hidden = false;
  $("conn").textContent = "series ended";
  $("conn").className = "down";
  setSource("off");
  $("stop").hidden = true;
}

async function pollSeries() {
  if (!document.hidden || !lastSeries) {
    try {
      const series = await getJson("series.json");
      const first = !lastSeries;
      lastSeries = series;
      renderSeries();
      if (first) eventsRun = series.run;  // the stream opened at load is its
      if (series.result !== "running") showSeriesEnded(series);
      else if (series.run && series.run !== eventsRun) connect();
    } catch (e) {
      // The hub restarting: the next poll tries again.
    }
  }
  setTimeout(pollSeries, SERIES_POLL_MS);
}

// Times tick between messages.
setInterval(() => {
  renderChain();
  if (lastPlan && currentKey) renderPlan();
}, 1000);

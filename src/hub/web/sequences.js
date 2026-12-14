// Sequences launcher and live/resumable sequence cards (docs/design/Program-Sequences.md).

let sequenceCatalog = [];
let sequenceRuns = [];
let selectedSeqFile = '';

function setSeqSomeAll(key, checked) {
  document.querySelectorAll(`[data-seq-some="${CSS.escape(key)}"]`).forEach((el) => {
    el.checked = checked;
  });
  updateSequenceSummary();
}

function renderSeqOption(o) {
  const req = o.presence === 'required' ? ' *' : '';
  if (o.kind === 'some_of') {
    const defaults = new Set(
      String(o.default || '')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean)
    );
    const vals = o.values || [];
    const boxes = vals
      .map((v) => {
        const checked = defaults.size ? defaults.has(v) : true;
        return `<label class="seq-check"><input type="checkbox" data-seq-some="${esc(o.key)}" value="${esc(v)}" ${checked ? 'checked' : ''} onchange="updateSequenceSummary()">${esc(v)}</label>`;
      })
      .join('');
    return `<div class="seq-opt-wide">
      <div class="seq-opt-head">
        <span>${esc(o.key)}${req}</span>
        <span class="seq-presets">
          <button type="button" class="secondary" onclick="setSeqSomeAll('${esc(o.key)}', true)">All (${vals.length})</button>
          <button type="button" class="secondary" onclick="setSeqSomeAll('${esc(o.key)}', false)">None</button>
        </span>
      </div>
      <div class="seq-checks">${boxes}</div>
    </div>`;
  }
  let ctrl = '';
  if (o.kind === 'one_of') {
    const blank = o.presence === 'optional' ? '<option value="">(default)</option>' : '';
    ctrl = `<select data-seq-opt="${esc(o.key)}" onchange="updateSequenceSummary()">${blank}${(o.values || [])
      .map((v) => `<option value="${esc(v)}" ${o.default === v ? 'selected' : ''}>${esc(v)}</option>`)
      .join('')}</select>`;
  } else if (o.kind === 'int_range') {
    ctrl = `<input type="number" data-seq-opt="${esc(o.key)}" min="${o.min}" max="${o.max}" value="${esc(o.default ?? '')}" placeholder="${o.min}..${o.max}" oninput="updateSequenceSummary()">`;
  } else {
    ctrl = `<input type="text" data-seq-opt="${esc(o.key)}" value="${esc(o.default ?? '')}" placeholder="${esc(o.presence)}">`;
  }
  return `<label>${esc(o.key)}${req}${ctrl}</label>`;
}

function updateSequenceSummary() {
  const el = document.getElementById('seqSummary');
  const sel = document.getElementById('seqSelect');
  if (!el || !sel) return;
  const spec = sequenceCatalog.find((s) => s.file === sel.value);
  if (!spec) {
    el.textContent = '';
    return;
  }
  const someBoxes = Array.from(document.querySelectorAll('[data-seq-some]'));
  const selectedCount = someBoxes.length
    ? someBoxes.filter((b) => b.checked).length
    : 1;
  const repInput = document.querySelector('[data-seq-opt="repeat"]');
  const repeat = Math.max(1, parseInt(repInput ? repInput.value : '1', 10) || 1);
  const iters = selectedCount * repeat;
  const stepsPerIter = (spec.steps || []).length;
  if (someBoxes.length && selectedCount === 0) {
    el.textContent = 'Select at least one item above to run.';
    return;
  }
  const stepsText = stepsPerIter ? ` (${iters * stepsPerIter} steps)` : '';
  el.textContent = `${selectedCount} selected × ${repeat} = ${iters} iteration${iters === 1 ? '' : 's'}${stepsText}`;
}

function updateSequenceCount() {
  const count = document.getElementById('seqCount');
  if (!count) return;
  const nCat = sequenceCatalog.length;
  const nRuns = sequenceRuns.length;
  const parts = [];
  if (nCat) parts.push(`${nCat} sequence${nCat === 1 ? '' : 's'}`);
  if (nRuns) parts.push(`${nRuns} recent run${nRuns === 1 ? '' : 's'}`);
  count.textContent = parts.join(' · ');
}

function renderSequenceForm() {
  const sel = document.getElementById('seqSelect');
  if (!sel) return;
  const spec = sequenceCatalog.find((s) => s.file === sel.value);
  const desc = document.getElementById('seqDesc');
  const grid = document.getElementById('seqOptsGrid');
  if (!spec) {
    if (desc) desc.textContent = sequenceCatalog.length ? '' : 'No sequence files found.';
    if (grid) grid.innerHTML = '';
    updateSequenceSummary();
    return;
  }
  selectedSeqFile = spec.file;
  if (desc) {
    const steps = spec.steps || [];
    desc.textContent = steps.length ? steps.join(' → ') : spec.id;
  }
  if (grid) grid.innerHTML = (spec.options || []).map(renderSeqOption).join('');
  updateSequenceSummary();
}

function sequenceGameName(spec) {
  if (spec.game_name) return spec.game_name;
  if (Array.isArray(spec.steps) && typeof programs !== 'undefined') {
    for (const stepProg of spec.steps) {
      const p = programs.find((x) => x.id === stepProg);
      if (p && (p.game_name || p.game_id)) return p.game_name || p.game_id;
    }
  }
  return spec.game_id || 'Other';
}

function renderSequenceCatalog() {
  const sel = document.getElementById('seqSelect');
  if (!sel) return;
  const prev = sel.value || selectedSeqFile;
  const nextHtml = groupedOptionsHtml(sequenceCatalog, {
    groupOf: sequenceGameName,
    valueOf: (s) => s.file,
    labelOf: (s) => `${s.title} (${s.id})`,
  });
  if (sel.innerHTML !== nextHtml) {
    sel.innerHTML = nextHtml;
    if (prev && sequenceCatalog.some((s) => s.file === prev)) sel.value = prev;
    renderSequenceForm();
  }
  updateSequenceCount();
}

function collectSequenceOptions() {
  const options = {};
  document.querySelectorAll('[data-seq-opt]').forEach((el) => {
    if (el.value !== '') options[el.dataset.seqOpt] = el.value;
  });
  const grouped = new Map();
  document.querySelectorAll('[data-seq-some]').forEach((el) => {
    const key = el.dataset.seqSome;
    if (!grouped.has(key)) grouped.set(key, []);
    if (el.checked) grouped.get(key).push(el.value);
  });
  for (const [key, vals] of grouped.entries()) {
    if (vals.length) options[key] = vals.join(',');
  }
  return options;
}

async function launchSequence() {
  const err = document.getElementById('seqLaunchErr');
  err.textContent = '';
  if (!selectedConsole) {
    err.textContent = 'Select a console first.';
    return;
  }
  const sel = document.getElementById('seqSelect');
  if (!sel || !sel.value) {
    err.textContent = 'Select a sequence first.';
    return;
  }
  const someBoxes = Array.from(document.querySelectorAll('[data-seq-some]'));
  if (someBoxes.length && !someBoxes.some((b) => b.checked)) {
    err.textContent = 'Select at least one item before launching.';
    return;
  }
  const body = {
    console: selectedConsole,
    file: sel.value,
    options: collectSequenceOptions(),
  };
  const r = await fetch('/api/sequences', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
  const j = await r.json();
  if (!r.ok) {
    err.textContent = j.error || 'Sequence launch failed';
    return;
  }
  await refreshAll();
}

async function resumeSequence(seqId) {
  const err = document.getElementById('seqLaunchErr');
  err.textContent = '';
  if (!selectedConsole) {
    err.textContent = 'Select a console first to resume ' + seqId + '.';
    return;
  }
  const r = await fetch('/api/sequences/' + encodeURIComponent(seqId) + '/resume', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ console: selectedConsole }),
  });
  const j = await r.json();
  if (!r.ok) {
    err.textContent = j.error || 'Sequence resume failed';
    return;
  }
  await refreshAll();
}

function renderSequenceRuns() {
  const box = document.getElementById('seqRunsList');
  if (!box) return;
  updateSequenceCount();
  if (!sequenceRuns.length) {
    box.innerHTML = '<span class="muted">No sequence runs recorded yet.</span>';
    return;
  }
  box.innerHTML = sequenceRuns
    .slice(0, 12)
    .map((s) => {
      const curStep = (s.steps || []).find((st) => st.index === s.running_step);
      const failStep = (s.steps || []).find((st) => st.status === 'failed');
      const progress = s.running_step
        ? `Step ${s.running_step} of ${s.total_steps}` + (curStep ? ` · ${curStep.program}` : '')
        : `${s.passed_steps}/${s.total_steps} steps passed`;
      const reason = failStep && failStep.reason ? ` · failed at #${failStep.index} (${failStep.program}): ${failStep.reason}` : '';
      const resumable =
        !s.abandoned &&
        s.resume_point != null &&
        (s.status === 'failed' || s.status === 'stopped' || s.status === 'pending');
      const resumeBtn = resumable
        ? `<button class="secondary" onclick="resumeSequence('${esc(s.seq_id)}')">Resume (step ${s.resume_point})</button>`
        : '';
      return `<div class="run-card seq-card">
        <div class="run-head">
          <div><strong>${esc(s.title)}</strong> <span class="muted">(${esc(s.seq_id)})</span></div>
          <div class="row">
            <span class="badge ${esc(s.status)}">${esc(s.status)}</span>
            ${resumeBtn}
          </div>
        </div>
        <div class="muted">${esc(progress)}${esc(reason)}</div>
      </div>`;
    })
    .join('');
}

async function loadSequences() {
  const r = await fetch('/api/sequences');
  if (!r.ok) return;
  const j = await r.json();
  sequenceCatalog = j.catalog || [];
  sequenceRuns = j.sequences || [];
  renderSequenceCatalog();
  renderSequenceRuns();
}

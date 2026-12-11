const $ = (sel) => document.querySelector(sel);

const consoleEl = $('#console');
const lineCountEl = $('#lineCount');
const filterEl = $('#filter');
const btnRun = $('#btn-run');
const btnStop = $('#btn-stop');
const btnClear = $('#btn-clear');

let lineCount = 0;

function append(text, cls = 'tail') {
  const lines = String(text).split(/\r?\n/);
  for (const raw of lines) {
    if (raw === '') continue;
    const span = document.createElement('span');
    let chosen = cls;
    if (cls === 'tail' && /Install command|install completed|Detection state/i.test(raw)) {
      chosen = 'hit';
    }
    span.className = `line ${chosen}`;
    span.textContent = `${tsPrefix()} ${raw}`;
    consoleEl.appendChild(span);
    lineCount++;
  }
  lineCountEl.textContent = `${lineCount.toLocaleString()} line${lineCount === 1 ? '' : 's'}`;
  consoleEl.scrollTop = consoleEl.scrollHeight;
}

function tsPrefix() {
  const d = new Date();
  const hh = String(d.getHours()).padStart(2, '0');
  const mm = String(d.getMinutes()).padStart(2, '0');
  const ss = String(d.getSeconds()).padStart(2, '0');
  return `[${hh}:${mm}:${ss}]`;
}

function setStep(step, state) {
  const el = document.querySelector(`#step-${step} .step-state`);
  if (!el) return;
  el.dataset.state = state;
  el.textContent =
    state === 'running' ? 'running' :
    state === 'ok' ? 'ok' :
    state === 'err' ? 'error' :
    'idle';
  const card = document.getElementById(`step-${step}`);
  card.dataset.active = state === 'running' ? 'true' : 'false';
}

window.api.onLog(({ stream, text }) => {
  append(text, stream);
});
window.api.onStep(({ step, state }) => setStep(step, state));

async function refreshEnv() {
  try {
    const env = await window.api.getEnv();
    document.getElementById('hostPill').textContent = `host: ${env.host}`;
    document.getElementById('userPill').textContent = `user: ${env.user}`;
    const elev = document.getElementById('elevPill');
    if (env.elevated) {
      elev.textContent = 'elevation: admin';
      elev.className = 'env-pill ok';
    } else {
      elev.textContent = 'elevation: NOT admin';
      elev.className = 'env-pill err';
    }
  } catch (e) {
    append(`[ENV] failed: ${e.message}`, 'err');
  }
}

btnRun.addEventListener('click', async () => {
  btnRun.disabled = true;
  consoleEl.innerHTML = '';
  lineCount = 0;
  lineCountEl.textContent = '0 lines';

  append('[RUN] Starting Intune Rapid Update sequence...', 'sys');

  const r1 = await window.api.restartIME();
  if (r1.code !== 0) {
    append(`[RUN] IME restart failed (exit ${r1.code}). Aborting.`, 'err');
    btnRun.disabled = false;
    return;
  }

  const r2 = await window.api.triggerSync();
  if (r2.code !== 0) {
    append(`[RUN] Sync trigger returned ${r2.code} — continuing to tail anyway.`, 'sys');
  }

  await window.api.startTail(filterEl.value || '');
  append('[RUN] Watching log. Hits should appear within 30–60s if assignment landed.', 'sys');

  btnRun.disabled = false;
});

btnStop.addEventListener('click', async () => {
  await window.api.stopTail();
  append('[STOP] Watcher stopped by user.', 'sys');
});

btnClear.addEventListener('click', () => {
  consoleEl.innerHTML = '';
  lineCount = 0;
  lineCountEl.textContent = '0 lines';
});

refreshEnv();
append('[READY] Intune Rapid Updater initialized. Click "Force Update Now" to begin.', 'sys');

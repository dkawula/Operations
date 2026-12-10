const $ = (id) => document.getElementById(id);

function renderTable(data) {
  const rows = Array.isArray(data) ? data : [data];
  if (!rows.length || typeof rows[0] !== 'object') return document.createTextNode(String(data));
  const cols = [...new Set(rows.flatMap((r) => Object.keys(r)))];
  const t = document.createElement('table');
  const head = t.insertRow();
  cols.forEach((c) => { const th = document.createElement('th'); th.textContent = c; head.appendChild(th); });
  rows.forEach((r) => { const tr = t.insertRow(); cols.forEach((c) => { tr.insertCell().textContent = r[c] ?? ''; }); });
  return t;   // textContent only: data from the kit is never treated as HTML
}

async function run(def) {
  const apply = $('apply').checked;
  const params = {};
  def.params.forEach((p) => { params[p] = $(p).value.trim(); });
  if (def.destructive) params.ConfirmName = $('ConfirmName').value.trim();
  $('status').textContent = `Running ${def.name}${apply ? '' : ' (WhatIf)'}...`;
  $('table').replaceChildren();
  const res = await window.kit.run(def.name, params, apply);
  $('raw').textContent = JSON.stringify(res, null, 2);
  if (!res.ok) {
    $('status').innerHTML = '';
    const e = document.createElement('span'); e.className = 'err';
    e.textContent = `Failed: ${(res.data && res.data.error) || res.stderr || 'exit ' + res.exitCode}`;
    $('status').appendChild(e);
    return;
  }
  $('status').textContent = `${def.label}: done${apply ? '' : ' (WhatIf, nothing changed)'}`;
  (res.notes || []).forEach((n) => { const p = document.createElement('div'); p.className = 'note'; p.textContent = n; $('status').appendChild(p); });
  if (res.data) $('table').appendChild(renderTable(res.data));
}

(async () => {
  $('kit').textContent = (await window.kit.info()).kit;
  $('apply').addEventListener('change', () => {
    const live = $('apply').checked;
    $('mode').className = `mode ${live ? 'live' : 'safe'}`;
    $('mode').textContent = live ? 'LIVE mode: actions will make real changes' : 'WhatIf mode: nothing will change';
  });
  for (const def of await window.kit.actions()) {
    const b = document.createElement('button');
    b.className = `action${def.changes ? ' changes' : ''}${def.destructive ? ' destructive' : ''}`;
    b.textContent = def.label;
    b.addEventListener('click', () => run(def));
    $('actions').appendChild(b);
  }
})();

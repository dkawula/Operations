// Tests the pwsh bridge without opening a window: node --test test/bridge.test.js
const test = require('node:test');
const assert = require('node:assert');
const path = require('node:path');
const fs = require('node:fs');
const os = require('node:os');
const { execFileSync } = require('node:child_process');
const { buildArgs, runAction } = require('../app/bridge');

const KIT = path.join(__dirname, '..', 'SampleKit', 'SampleKit.ps1');
const STATE = path.join(os.tmpdir(), 'samplekit-state.json');
let hasPwsh = true;
try { execFileSync(process.env.PWSH_PATH || 'pwsh', ['-NoProfile', '-Command', '1']); } catch { hasPwsh = false; }

test('adds -WhatIf unless apply is on', () => {
  assert.ok(buildArgs(KIT, 'StopVM', { VMName: 'LAB-WIN11' }).includes('-WhatIf'));
  assert.ok(!buildArgs(KIT, 'StopVM', { VMName: 'LAB-WIN11' }, { apply: true }).includes('-WhatIf'));
});

test('refuses anything that could inject code', () => {
  assert.throws(() => buildArgs(KIT, 'Status; Remove-Item C:\\', {}));
  assert.throws(() => buildArgs(KIT, 'StopVM', { VMName: 'LAB-1"; Remove-Item *' }));
  assert.throws(() => buildArgs(KIT, 'StopVM', { 'VMName -Force': 'x' }));
  assert.throws(() => buildArgs(KIT, 'StopVM', { VMName: '$(Get-Process)' }));
});

test('a destructive action needs the typed name before pwsh even starts', () => {
  assert.throws(() => buildArgs(KIT, 'ResetLab', {}, { apply: true, destructive: true }), /typed confirmation/);
});

test('Status returns JSON from the real kit', { skip: !hasPwsh && 'pwsh not installed' }, async () => {
  fs.rmSync(STATE, { force: true });
  const r = await runAction(KIT, 'Status', {});
  assert.equal(r.exitCode, 0, r.stderr);
  assert.equal(r.data[0].Lab, 'rg-seminar-lab');
});

test('StopVM in WhatIf mode changes nothing', { skip: !hasPwsh && 'pwsh not installed' }, async () => {
  fs.rmSync(STATE, { force: true });
  const r = await runAction(KIT, 'StopVM', { VMName: 'LAB-WIN11' });
  assert.ok(r.ok, r.stderr);
  assert.match(r.data[0].Result, /What if/);
  const list = await runAction(KIT, 'ListVMs', {});
  assert.equal(list.data.find((v) => v.Name === 'LAB-WIN11').Power, 'Running');
});

test('StopVM with apply changes the simulated lab', { skip: !hasPwsh && 'pwsh not installed' }, async () => {
  fs.rmSync(STATE, { force: true });
  const r = await runAction(KIT, 'StopVM', { VMName: 'LAB-WIN11' }, { apply: true });
  assert.equal(r.data[0].Result, 'Stopped');
  fs.rmSync(STATE, { force: true });
});

test('the kit itself refuses a wrong confirmation name', { skip: !hasPwsh && 'pwsh not installed' }, async () => {
  const r = await runAction(KIT, 'ResetLab', { ConfirmName: 'rg-prod' }, { apply: true, destructive: true });
  assert.equal(r.ok, false);
  assert.match(r.data.error, /Type the lab name/);
});

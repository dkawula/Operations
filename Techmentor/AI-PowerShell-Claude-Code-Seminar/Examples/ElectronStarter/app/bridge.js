// The only place the app touches PowerShell. Validates everything, then spawns pwsh with an
// argument ARRAY (never a command string), so nothing typed in the window can inject code.
const { spawn } = require('node:child_process');
const path = require('node:path');

const NAME = /^[A-Za-z][A-Za-z0-9]{0,40}$/;
const SAFE_VALUE = /^[A-Za-z0-9 ._@:\/-]{0,200}$/;

function buildArgs(kitPath, action, params = {}, opts = {}) {
  if (!NAME.test(action)) throw new Error(`Bad action name: ${action}`);
  const args = ['-NoProfile', '-NonInteractive', '-File', path.resolve(kitPath), '-Action', action, '-OutputFormat', 'Json'];
  for (const [key, value] of Object.entries(params)) {
    if (!NAME.test(key)) throw new Error(`Bad parameter name: ${key}`);
    if (value === undefined || value === null || value === '') continue;
    const v = String(value);
    if (!SAFE_VALUE.test(v)) throw new Error(`Value for ${key} has characters that are not allowed`);
    args.push(`-${key}`, v);
  }
  if (!opts.apply) args.push('-WhatIf');                       // WhatIf unless the user switched it off
  if (opts.apply && opts.destructive && !params.ConfirmName) {
    throw new Error('A destructive action needs the typed confirmation name.');
  }
  return args;
}

function runAction(kitPath, action, params, opts = {}) {
  const args = buildArgs(kitPath, action, params, opts);
  const pwsh = opts.pwsh || process.env.PWSH_PATH || 'pwsh';
  return new Promise((resolve) => {
    const child = spawn(pwsh, args, { windowsHide: true });
    let out = '', err = '';
    child.stdout.on('data', (d) => (out += d));
    child.stderr.on('data', (d) => (err += d));
    child.on('error', (e) => resolve({ ok: false, exitCode: -1, data: null, stderr: e.message, args }));
    child.on('close', (code) => {
      // -WhatIf messages go to the host, so keep any non-JSON lines as "notes".
      const lines = out.split(/\r?\n/).filter(Boolean);
      const jsonLine = [...lines].reverse().find((l) => /^[\[{]/.test(l.trim()));
      let data = null;
      try { data = jsonLine ? JSON.parse(jsonLine) : null; } catch { /* leave null */ }
      const notes = lines.filter((l) => l !== jsonLine);
      resolve({ ok: code === 0 && !(data && data.error), exitCode: code, data, notes, stderr: err.trim(), args });
    });
  });
}

module.exports = { buildArgs, runAction };

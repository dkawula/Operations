const { app, BrowserWindow, ipcMain } = require('electron');
const path = require('node:path');
const { runAction } = require('./bridge');
const actions = require('./actions.json');

// Point this at YOUR kit. The starter ships with the simulated SampleKit.
const KIT = process.env.KIT_PATH || path.join(__dirname, '..', 'SampleKit', 'SampleKit.ps1');

function createWindow() {
  const win = new BrowserWindow({
    width: 1100, height: 720, title: 'Kit Console',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, nodeIntegration: false, sandbox: true },
  });
  win.loadFile(path.join(__dirname, 'index.html'));
}

ipcMain.handle('kit:actions', () => actions);
ipcMain.handle('kit:info', () => ({ kit: KIT }));
ipcMain.handle('kit:run', (_e, { action, params, apply }) => {
  const def = actions.find((a) => a.name === action);
  if (!def) return { ok: false, stderr: `Unknown action ${action}` };
  const allowed = Object.fromEntries(Object.entries(params || {}).filter(([k]) => def.params.includes(k) || k === 'ConfirmName'));
  return runAction(KIT, action, allowed, { apply: Boolean(apply), destructive: Boolean(def.destructive) });
});

app.whenReady().then(createWindow);
app.on('window-all-closed', () => app.quit());

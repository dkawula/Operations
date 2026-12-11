const { app, BrowserWindow, ipcMain } = require('electron');
const { spawn, exec } = require('child_process');
const path = require('path');
const os = require('os');

let mainWindow = null;
let tailChild = null;

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1100,
    height: 780,
    minWidth: 900,
    minHeight: 600,
    backgroundColor: '#0f0f1a',
    title: 'Intune Rapid Updater',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
    },
  });

  mainWindow.loadFile(path.join(__dirname, 'renderer', 'index.html'));

  mainWindow.on('closed', () => {
    stopTail();
    mainWindow = null;
  });
}

app.whenReady().then(() => {
  createWindow();
});

app.on('window-all-closed', () => {
  stopTail();
  if (process.platform !== 'darwin') app.quit();
});

function isElevated() {
  return new Promise((resolve) => {
    exec('net session', (err) => resolve(!err));
  });
}

function send(channel, payload) {
  if (mainWindow && !mainWindow.isDestroyed()) {
    mainWindow.webContents.send(channel, payload);
  }
}

function runPS(scriptBlock) {
  return new Promise((resolve) => {
    const ps = spawn(
      'powershell.exe',
      [
        '-NoProfile',
        '-NonInteractive',
        '-ExecutionPolicy',
        'Bypass',
        '-Command',
        scriptBlock,
      ],
      { windowsHide: true }
    );

    let stdout = '';
    let stderr = '';

    ps.stdout.on('data', (d) => {
      const text = d.toString();
      stdout += text;
      send('log:line', { stream: 'out', text });
    });
    ps.stderr.on('data', (d) => {
      const text = d.toString();
      stderr += text;
      send('log:line', { stream: 'err', text });
    });
    ps.on('close', (code) => resolve({ code, stdout, stderr }));
  });
}

ipcMain.handle('action:restart-ime', async () => {
  send('step:status', { step: 'ime', state: 'running' });
  const script = `
    try {
      $svc = Get-Service -Name 'IntuneManagementExtension' -ErrorAction Stop
      Write-Output "[IME] Current state: $($svc.Status)"
      Restart-Service -Name 'IntuneManagementExtension' -Force -ErrorAction Stop
      Start-Sleep -Seconds 2
      $svc = Get-Service -Name 'IntuneManagementExtension'
      Write-Output "[IME] New state: $($svc.Status)"
      Write-Output "[IME] OK"
    } catch {
      Write-Error $_.Exception.Message
      exit 1
    }
  `;
  const result = await runPS(script);
  send('step:status', {
    step: 'ime',
    state: result.code === 0 ? 'ok' : 'err',
  });
  return result;
});

ipcMain.handle('action:trigger-sync', async () => {
  send('step:status', { step: 'sync', state: 'running' });
  const script = `
    try {
      $tasks = Get-ScheduledTask -TaskPath '\\Microsoft\\Windows\\EnterpriseMgmt\\*\\' -TaskName 'PushLaunch' -ErrorAction SilentlyContinue
      if (-not $tasks) {
        Write-Output "[SYNC] No PushLaunch tasks found — device may not be MDM-enrolled."
        exit 2
      }
      Write-Output "[SYNC] Found $($tasks.Count) PushLaunch task(s). Triggering..."
      foreach ($t in $tasks) {
        Start-ScheduledTask -InputObject $t
        Write-Output "[SYNC]   triggered: $($t.TaskPath)$($t.TaskName)"
      }
      Write-Output "[SYNC] OK"
    } catch {
      Write-Error $_.Exception.Message
      exit 1
    }
  `;
  const result = await runPS(script);
  send('step:status', {
    step: 'sync',
    state: result.code === 0 ? 'ok' : 'err',
  });
  return result;
});

ipcMain.handle('action:start-tail', async (_evt, { filter }) => {
  stopTail();
  send('step:status', { step: 'tail', state: 'running' });

  const safeFilter = String(filter || '').replace(/'/g, "''");
  const logPath =
    'C:\\ProgramData\\Microsoft\\IntuneManagementExtension\\Logs\\AppWorkload.log';

  const script = `
    $logPath = '${logPath}'
    if (-not (Test-Path $logPath)) {
      Write-Error "Log not found: $logPath"
      exit 3
    }
    Write-Output "[TAIL] Watching $logPath"
    Write-Output "[TAIL] Filter: '${safeFilter}'"
    if ('${safeFilter}' -eq '') {
      Get-Content -Path $logPath -Tail 0 -Wait
    } else {
      Get-Content -Path $logPath -Tail 0 -Wait | Select-String -Pattern '${safeFilter}' | ForEach-Object { $_.Line }
    }
  `;

  tailChild = spawn(
    'powershell.exe',
    [
      '-NoProfile',
      '-NonInteractive',
      '-ExecutionPolicy',
      'Bypass',
      '-Command',
      script,
    ],
    { windowsHide: true }
  );

  tailChild.stdout.on('data', (d) => {
    send('log:line', { stream: 'tail', text: d.toString() });
  });
  tailChild.stderr.on('data', (d) => {
    send('log:line', { stream: 'err', text: d.toString() });
  });
  tailChild.on('close', (code) => {
    send('log:line', {
      stream: 'sys',
      text: `[TAIL] watcher exited (code ${code})\n`,
    });
    send('step:status', { step: 'tail', state: 'idle' });
    tailChild = null;
  });

  return { started: true };
});

ipcMain.handle('action:stop-tail', async () => {
  stopTail();
  return { stopped: true };
});

ipcMain.handle('action:env', async () => {
  return {
    host: os.hostname(),
    user: os.userInfo().username,
    elevated: await isElevated(),
  };
});

function stopTail() {
  if (tailChild && !tailChild.killed) {
    try {
      // Kill the entire PS process tree
      spawn('taskkill', ['/PID', String(tailChild.pid), '/F', '/T']);
    } catch (_) {
      try {
        tailChild.kill('SIGKILL');
      } catch (_) {}
    }
    tailChild = null;
    send('step:status', { step: 'tail', state: 'idle' });
  }
}

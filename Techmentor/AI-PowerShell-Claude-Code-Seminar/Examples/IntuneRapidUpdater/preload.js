const { contextBridge, ipcRenderer } = require('electron');

contextBridge.exposeInMainWorld('api', {
  restartIME: () => ipcRenderer.invoke('action:restart-ime'),
  triggerSync: () => ipcRenderer.invoke('action:trigger-sync'),
  startTail: (filter) => ipcRenderer.invoke('action:start-tail', { filter }),
  stopTail: () => ipcRenderer.invoke('action:stop-tail'),
  getEnv: () => ipcRenderer.invoke('action:env'),
  onLog: (cb) => {
    const handler = (_evt, payload) => cb(payload);
    ipcRenderer.on('log:line', handler);
    return () => ipcRenderer.removeListener('log:line', handler);
  },
  onStep: (cb) => {
    const handler = (_evt, payload) => cb(payload);
    ipcRenderer.on('step:status', handler);
    return () => ipcRenderer.removeListener('step:status', handler);
  },
});

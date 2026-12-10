const { contextBridge, ipcRenderer } = require('electron');
// The window gets exactly three functions. No Node, no file system, no shell.
contextBridge.exposeInMainWorld('kit', {
  actions: () => ipcRenderer.invoke('kit:actions'),
  info: () => ipcRenderer.invoke('kit:info'),
  run: (action, params, apply) => ipcRenderer.invoke('kit:run', { action, params, apply }),
});

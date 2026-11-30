const { contextBridge, ipcRenderer } = require('electron');

// Only the first-run setup window uses a preload; the workspace is plain HTTP.
contextBridge.exposeInMainWorld('dingbellSetup', {
  provision: (input) => ipcRenderer.invoke('desktop:provision', input),
});

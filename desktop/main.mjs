import { spawn } from 'node:child_process';
import { appendFileSync, existsSync, mkdirSync, readFileSync, renameSync, statSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:net';
import { dirname, join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { app, BrowserWindow, dialog, ipcMain, Menu, shell } from 'electron';
import { readDesktopSettings, settingsEnvironment, SETTINGS_FILE } from './settings.mjs';
import {
  RELEASES_URL,
  fetchLatestRelease,
  installPreparedUpdate,
  isNewerVersion,
  prepareUpdate,
} from './updater.mjs';

/**
 * Electron shell for the standalone DingBell server.
 *
 * The window is a plain browser pointed at loopback; all business logic stays in
 * the Node build, which runs as a separate process so a heavy AI turn cannot
 * freeze the UI. Nothing is exposed to the renderer beyond HTTP.
 */

app.setName('DingBell');
// Tests and portable installs can redirect every runtime file away from the default profile.
if (process.env.DINGBELL_DESKTOP_USER_DATA) app.setPath('userData', process.env.DINGBELL_DESKTOP_USER_DATA);

const root = join(import.meta.dirname, '..');
const runtimeDirectory = app.isPackaged ? join(process.resourcesPath, 'runtime') : join(root, 'dist', 'node');
const serverDirectory = join(runtimeDirectory, 'server');
const clientDirectory = join(runtimeDirectory, 'client');
const migrationsDirectory = app.isPackaged ? join(process.resourcesPath, 'migrations') : join(root, 'migrations');
const dataDirectory = join(app.getPath('userData'), 'data');
const secretsPath = join(app.getPath('userData'), 'desktop-secrets.json');
const accountPath = join(app.getPath('userData'), 'account.txt');
const logPath = join(app.getPath('userData'), 'server.log');
const settingsPath = join(app.getPath('userData'), SETTINGS_FILE);

/**
 * The local owner is created on first launch so the app opens straight into the
 * workspace. Override with DINGBELL_DESKTOP_EMAIL / _PASSWORD / _NAME /
 * _WORKSPACE before the first start; later starts reuse the saved account.
 */
const defaultOwner = {
  email: process.env.DINGBELL_DESKTOP_EMAIL ?? 'admin@dingbell.local',
  password: process.env.DINGBELL_DESKTOP_PASSWORD ?? 'DingBell-Local-2026',
  name: process.env.DINGBELL_DESKTOP_NAME ?? '管理员',
  workspaceName: process.env.DINGBELL_DESKTOP_WORKSPACE ?? '我的工作区',
};

/** @type {import('node:child_process').ChildProcess | undefined} */
let server;
/** @type {BrowserWindow | undefined} */
let mainWindow;
/** @type {BrowserWindow | undefined} */
let setupWindow;
/** @type {string | undefined} */
let baseUrl;
/** @type {{email: string; password: string} | undefined} */
let pendingSignIn;
let quitting = false;
let updateBusy = false;
/** @type {{version: string; stagingApp: string} | undefined} */
let preparedUpdate;

const UPDATE_CHECK_INTERVAL_MS = 6 * 60 * 60 * 1000;

async function loadDesktopModule() {
  const path = join(serverDirectory, 'desktop.mjs');
  return import(pathToFileURL(path).href);
}

function writeLog(line) {
  try {
    mkdirSync(join(logPath, '..'), { recursive: true });
    appendFileSync(logPath, `${new Date().toISOString()} ${line}\n`);
  } catch {
    // Logging must never stop the app from starting.
  }
}

/** Keeps one previous run's log instead of letting a long-lived file grow without bound. */
function rotateLog() {
  try {
    if (statSync(logPath, { throwIfNoEntry: false })?.size > 5 * 1024 * 1024) renameSync(logPath, `${logPath}.1`);
  } catch {
    // A failed rotation is not worth blocking startup.
  }
}

function freePort() {
  return new Promise((resolve, reject) => {
    const probe = createServer();
    probe.unref();
    probe.once('error', reject);
    probe.listen(0, '127.0.0.1', () => {
      const address = probe.address();
      const port = typeof address === 'object' && address ? address.port : 0;
      probe.close(() => (port ? resolve(port) : reject(new Error('NO_FREE_PORT'))));
    });
  });
}

function startServer(secrets, settings, port) {
  const url = `http://127.0.0.1:${port}`;
  // The allowlist lives in desktop-settings.json because a desktop install has no
  // deployment operator to set AI_MODEL_ALLOWED_HOSTS before the app starts.
  const settingsEnv = settingsEnvironment(settings);
  const child = spawn(process.execPath, [join(serverDirectory, 'server.mjs')], {
    env: {
      ...process.env,
      ELECTRON_RUN_AS_NODE: '1',
      APP_BASE_URL: url,
      HOST: '127.0.0.1',
      PORT: String(port),
      DINGBELL_DATA_DIR: dataDirectory,
      DINGBELL_MIGRATIONS_DIR: migrationsDirectory,
      DINGBELL_ASSETS_DIR: clientDirectory,
      NODE_ENV: 'production',
      // No public callback in a desktop install; the coordinator sweeps Ozon on a timer.
      DINGBELL_LOCAL_MODE: '1',
      ...settingsEnv,
      ...secrets,
    },
    stdio: ['ignore', 'pipe', 'pipe'],
    windowsHide: true,
  });
  child.stdout?.on('data', chunk => writeLog(`out ${String(chunk).trimEnd()}`));
  child.stderr?.on('data', chunk => writeLog(`err ${String(chunk).trimEnd()}`));
  child.once('error', error => {
    writeLog(`server spawn failed: ${error instanceof Error ? error.stack ?? error.message : String(error)}`);
  });
  child.once('exit', (code, signal) => {
    writeLog(`server exited code=${code ?? 'null'} signal=${signal ?? 'null'}`);
    if (!quitting) {
      // Windows users have no console, so the dialog carries the tail of the log.
      const tail = diagnosticTail();
      dialog.showErrorBox('DingBell 已停止', `本地服务进程意外退出（code=${code ?? 'null'} signal=${signal ?? 'null'}）。\n\n${tail}\n\n日志：${logPath}`);
      app.quit();
    }
  });
  return { child, url };
}

/**
 * Collects the lines a user can paste into a bug report: the runtime versions,
 * the packaged paths and the tail of the failing server log. Windows installs
 * have no console, so this is the only way to see why the child process died.
 */
function diagnosticTail() {
  const lines = [
    `electron=${process.versions.electron ?? 'unknown'} node=${process.versions.node ?? 'unknown'} chrome=${process.versions.chrome ?? 'unknown'}`,
    `platform=${process.platform} arch=${process.arch} packaged=${app.isPackaged}`,
    `server=${serverDirectory} (${existsSync(join(serverDirectory, 'server.mjs')) ? 'present' : 'MISSING'})`,
    `migrations=${migrationsDirectory} (${existsSync(migrationsDirectory) ? 'present' : 'MISSING'})`,
    `data=${dataDirectory}`,
  ];
  try {
    const log = readFileSync(logPath, 'utf8').trimEnd().split(/\r?\n/);
    lines.push('--- server.log tail ---', ...log.slice(-12));
  } catch {
    lines.push('--- server.log unavailable ---');
  }
  return lines.join('\n').slice(-2000);
}

async function waitForHealth(url, child, timeoutMs = 60_000) {
  const deadline = Date.now() + timeoutMs;
  for (;;) {
    if (child.exitCode !== null) throw new Error('SERVER_EXITED');
    try {
      const response = await fetch(`${url}/api/health`, { signal: AbortSignal.timeout(1_500) });
      if (response.ok) return;
    } catch {
      // The listener is not up yet.
    }
    if (Date.now() > deadline) throw new Error('SERVER_TIMEOUT');
    await new Promise(done => setTimeout(done, 250));
  }
}

function packagedAppPath() {
  let path = app.getAppPath();
  while (path && dirname(path) !== path && !path.endsWith('.app')) path = dirname(path);
  return path.endsWith('.app') ? path : undefined;
}

async function installUpdate() {
  if (!preparedUpdate) return;
  const backupDirectory = join(app.getPath('userData'), 'update', `backup-${preparedUpdate.version}`);
  try {
    const script = await installPreparedUpdate({
      prepared: preparedUpdate,
      destination: packagedAppPath(),
      appExecutable: process.execPath,
      backupDirectory,
      pid: process.pid,
      platform: process.platform,
    });
    writeLog(`update installer staged: ${script}`);
    app.quit();
  } catch (error) {
    writeLog(`update install failed: ${error instanceof Error ? error.message : String(error)}`);
    dialog.showErrorBox('DingBell 升级失败', '升级程序未能启动，请手动下载安装包覆盖安装。\n发布页会在浏览器中打开。');
    void shell.openExternal(RELEASES_URL);
  }
}

async function promptUpdate() {
  if (!preparedUpdate) return;
  const destination = process.platform === 'darwin' ? packagedAppPath() : process.execPath;
  if (!destination) {
    writeLog('update install skipped: cannot locate application path');
    return;
  }
  const choice = await dialog.showMessageBox({
    type: 'question',
    buttons: ['立即安装', '稍后'],
    defaultId: 0,
    cancelId: 1,
    message: `发现 DingBell ${preparedUpdate.version}`,
    detail: '更新包已下载并通过 SHA-256 校验。\n点击“立即安装”后应用会退出并自动替换为新版本，本机数据不会改动。',
  });
  if (choice.response === 0) await installUpdate();
}

async function checkForUpdates(interactive = false) {
  if (!app.isPackaged) {
    if (interactive) void dialog.showMessageBox({ type: 'info', message: '开发模式不检查更新', detail: '只有打包后的桌面应用会从 GitHub Release 检查新版本。' });
    return;
  }
  if (process.platform !== 'darwin' && process.platform !== 'win32') {
    if (interactive) void shell.openExternal(RELEASES_URL);
    return;
  }
  if (updateBusy) return;
  updateBusy = true;
  try {
    const release = await fetchLatestRelease();
    const version = String(release?.tag_name ?? '').replace(/^v/, '');
    if (!isNewerVersion(version, app.getVersion())) {
      writeLog(`update check: ${version || 'unknown'} is not newer than ${app.getVersion()}`);
      if (interactive) void dialog.showMessageBox({ type: 'info', message: '已是最新版本', detail: `当前版本 ${app.getVersion()}` });
      return;
    }
    if (preparedUpdate?.version !== version) {
      const directory = join(app.getPath('userData'), 'update');
      preparedUpdate = await prepareUpdate(release, directory, {
        platform: process.platform,
        // Only one Windows installer exists, so never depend on how the host reports its architecture.
        arch: process.platform === 'win32' ? 'x64' : process.arch,
      });
    }
    writeLog(`update ready: ${version}`);
    await promptUpdate();
  } catch (error) {
    writeLog(`update check failed: ${error instanceof Error ? error.message : String(error)}`);
    if (interactive) void dialog.showMessageBox({ type: 'warning', message: '检查更新失败', detail: '请稍后重试，或打开 GitHub 发布页手动下载。' });
  } finally {
    updateBusy = false;
  }
}

function scheduleUpdateChecks() {
  if (!app.isPackaged || (process.platform !== 'darwin' && process.platform !== 'win32')) return;
  setTimeout(() => void checkForUpdates(false), 10_000).unref();
  setInterval(() => void checkForUpdates(false), UPDATE_CHECK_INTERVAL_MS).unref();
}

function installApplicationMenu() {
  const help = {
    label: '帮助',
    submenu: [
      { label: '检查更新…', click: () => void checkForUpdates(true) },
      { type: 'separator' },
      { label: 'GitHub 发布页', click: () => void shell.openExternal(RELEASES_URL) },
    ],
  };
  if (process.platform === 'darwin') {
    Menu.setApplicationMenu(Menu.buildFromTemplate([
      { role: 'appMenu', submenu: [{ role: 'about' }, { type: 'separator' }, { role: 'hide' }, { role: 'hideOthers' }, { role: 'unhide' }, { type: 'separator' }, { role: 'quit' }] },
      { role: 'fileMenu', submenu: [{ role: 'close' }] },
      { role: 'editMenu', submenu: [{ role: 'undo' }, { role: 'redo' }, { type: 'separator' }, { role: 'cut' }, { role: 'copy' }, { role: 'paste' }, { role: 'selectAll' }] },
      { role: 'windowMenu', submenu: [{ role: 'minimize' }, { role: 'zoom' }, { type: 'separator' }, { role: 'front' }] },
      help,
    ]));
    return;
  }
  // Windows and Linux use the same in-app entry so users can update without hunting for the installer.
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { role: 'fileMenu', submenu: [{ role: 'quit', label: '退出' }] },
    { role: 'editMenu' },
    { role: 'viewMenu' },
    help,
  ]));
}

function harden(window) {
  window.webContents.setWindowOpenHandler(({ url }) => {
    if (baseUrl && url.startsWith(`${baseUrl}/`)) return { action: 'allow' };
    void shell.openExternal(url);
    return { action: 'deny' };
  });
  window.webContents.on('will-navigate', (event, url) => {
    if (!baseUrl || !url.startsWith(`${baseUrl}/`)) {
      event.preventDefault();
      void shell.openExternal(url);
    }
  });
  window.webContents.on('will-attach-webview', event => event.preventDefault());
}

function windowFrameOptions() {
  // macOS hides the native title bar so the traffic lights sit over the icon rail.
  // Windows and Linux keep their native frame, because they draw their own caption buttons.
  return process.platform === 'darwin'
    ? { titleBarStyle: 'hidden', trafficLightPosition: { x: 12, y: 14 } }
    : {};
}

function createMainWindow() {
  const window = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 1024,
    minHeight: 680,
    show: false,
    title: 'DingBell',
    backgroundColor: '#faf9f6',
    autoHideMenuBar: false,
    ...windowFrameOptions(),
    webPreferences: {
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      spellcheck: false,
    },
  });
  harden(window);
  window.once('ready-to-show', () => window.show());
  window.on('closed', () => {
    mainWindow = undefined;
  });
  mainWindow = window;
  return window;
}

async function openWorkspace(window) {
  if (pendingSignIn) {
    const { email, password } = pendingSignIn;
    pendingSignIn = undefined;
    await window.loadURL(`${baseUrl}/login`);
    const body = JSON.stringify(JSON.stringify({ email, password, rememberMe: true }));
    const status = await window.webContents.executeJavaScript(
      `fetch('/api/auth/sign-in/email',{method:'POST',headers:{'content-type':'application/json'},body:${body}}).then(r=>r.status).catch(()=>0)`,
    );
    if (status !== 200) writeLog(`automatic sign-in returned ${status}`);
  }
  await window.loadURL(`${baseUrl}/workspace`);
}

const messages = {  DESKTOP_INVALID_EMAIL: '请输入有效的邮箱地址。',
  DESKTOP_INVALID_NAME: '请填写你的称呼。',
  DESKTOP_INVALID_WORKSPACE: '请填写工作区名称。',
  DESKTOP_INVALID_PASSWORD: '密码需要 8 到 128 个字符。',
  DESKTOP_ALREADY_PROVISIONED: '这台电脑已经创建过账号，请重新启动应用并直接登录。',
};

function createSetupWindow() {
  return new Promise((resolve, reject) => {
    let provisioned = false;
    const window = new BrowserWindow({
      width: 720,
      height: 780,
      resizable: false,
      show: false,
      title: 'DingBell · 首次设置',
      backgroundColor: '#faf9f6',
      ...windowFrameOptions(),
      webPreferences: {
        preload: join(import.meta.dirname, 'preload.cjs'),
        contextIsolation: true,
        nodeIntegration: false,
        sandbox: false,
      },
    });
    harden(window);
    window.once('ready-to-show', () => window.show());
    window.on('closed', () => {
      setupWindow = undefined;
      ipcMain.removeHandler('desktop:provision');
      if (provisioned) resolve();
      else reject(new Error('SETUP_CLOSED'));
    });
    ipcMain.handle('desktop:provision', async (event, input) => {
      if (event.sender !== window.webContents) return { ok: false, error: '请求来源无效。' };
      if (!input || typeof input !== 'object') return { ok: false, error: '请检查输入内容。' };
      try {
        const desktop = await loadDesktopModule();
        await desktop.provisionDesktopOwner({ dataDirectory, migrationsDirectory, input });
        pendingSignIn = { email: String(input.email).trim().toLowerCase(), password: String(input.password) };
        provisioned = true;
        return { ok: true };
      } catch (error) {
        writeLog(`provision failed: ${error instanceof Error ? error.message : String(error)}`);
        const code = error instanceof Error ? error.message : '';
        return { ok: false, error: messages[code] ?? '创建账号失败，请检查日志后重试。' };
      }
    });
    setupWindow = window;
    window.loadFile(join(import.meta.dirname, 'setup.html')).catch(reject);
  });
}

/**
 * Creates the built-in owner and leaves a readable note next to the data, because
 * the password is only displayed here and the local build has no mail-based
 * password recovery.
 */
async function provisionDefaultOwner(desktop) {
  await desktop.provisionDesktopOwner({ dataDirectory, migrationsDirectory, input: defaultOwner });
  pendingSignIn = { email: defaultOwner.email.trim().toLowerCase(), password: defaultOwner.password };
  writeLog(`provisioned local owner ${defaultOwner.email}`);
  try {
    mkdirSync(join(accountPath, '..'), { recursive: true });
    writeFileSync(
      accountPath,
      [
        'DingBell 本机账号',
        `邮箱：${defaultOwner.email}`,
        `密码：${defaultOwner.password}`,
        `工作区：${defaultOwner.workspaceName}`,
        '',
        '此文件在首次启动创建账号时生成，权限 0600。删除它不影响登录。',
        '如忘记密码：退出应用，备份并移走 data 目录后重新启动，会重新创建默认账号。',
        '',
      ].join('\n'),
      { mode: 0o600 },
    );
  } catch {
    // The account already exists; failing to write the note must not block startup.
  }
}

async function boot() {
  // Electron forbids loading an ESM main module that awaits before `whenReady`;
  // every async step lives here, after the app is ready.
  rotateLog();
  const desktop = await loadDesktopModule();
  const secrets = desktop.readDesktopSecrets(secretsPath);
  if (!desktop.desktopOwnerExists(dataDirectory)) {
    try {
      await provisionDefaultOwner(desktop);
    } catch (error) {
      // A bad override must not strand the user: fall back to the manual form.
      writeLog(`default owner provisioning failed: ${error instanceof Error ? error.stack ?? error.message : String(error)}`);
      await createSetupWindow();
    }
  }
  if (!existsSync(join(serverDirectory, 'server.mjs'))) {
    throw new Error(`SERVER_BUNDLE_MISSING: ${serverDirectory}`);
  }
  writeLog(`runtime electron=${process.versions.electron ?? 'unknown'} node=${process.versions.node ?? 'unknown'} platform=${process.platform} arch=${process.arch}`);
  writeLog(`paths server=${serverDirectory} migrations=${migrationsDirectory} data=${dataDirectory}`);
  const settings = readDesktopSettings(settingsPath);
  if (settings.warning) writeLog(`desktop settings: ${settings.warning}`);
  if (settings.aiModelAllowedHosts.length) writeLog(`allowed model hosts: ${settings.aiModelAllowedHosts.join(',')}`);
  const port = await freePort();
  const started = startServer(secrets, settings, port);
  server = started.child;
  baseUrl = started.url;
  await waitForHealth(baseUrl, server);
  writeLog(`serving ${baseUrl} from ${serverDirectory}`);
  const window = createMainWindow();
  await openWorkspace(window);
}

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => {
    const window = mainWindow ?? setupWindow;
    if (!window) return;
    if (window.isMinimized()) window.restore();
    window.focus();
  });
  app.whenReady().then(async () => {
    installApplicationMenu();
    await boot();
    scheduleUpdateChecks();
  }).catch(error => {
      writeLog(`boot failed: ${error instanceof Error ? error.stack ?? error.message : String(error)}`);
      if (error instanceof Error && error.message === 'SETUP_CLOSED') {
        app.quit();
        return;
      }
      dialog.showErrorBox('DingBell 无法启动', `${error instanceof Error ? error.message : String(error)}\n\n日志：${logPath}`);
      app.quit();
  });
  app.on('activate', () => {
    if (!mainWindow && baseUrl) void openWorkspace(createMainWindow());
  });
  app.on('window-all-closed', () => {
    if (process.platform !== 'darwin') app.quit();
  });
  app.on('before-quit', event => {
    if (quitting) return;
    const child = server;
    if (!child || child.exitCode !== null) {
      quitting = true;
      return;
    }
    // Give SQLite a clean SIGTERM shutdown instead of killing the writer mid-transaction.
    event.preventDefault();
    quitting = true;
    server = undefined;
    const resumeQuit = () => app.quit();
    child.once('exit', resumeQuit);
    child.kill('SIGTERM');
    setTimeout(resumeQuit, 5_000).unref();
  });
}

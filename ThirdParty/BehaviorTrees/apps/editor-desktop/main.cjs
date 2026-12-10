const { app, BrowserWindow, Menu, net, protocol, session, shell } = require('electron');
const { stat } = require('node:fs/promises');
const { basename, extname, join, resolve, sep } = require('node:path');
const { pathToFileURL } = require('node:url');

const SCHEME = 'behaviortrees';
const HOST = 'editor';
const EDITOR_URL = `${SCHEME}://${HOST}/`;
const WEB_ROOT = app.isPackaged ? join(__dirname, 'web') : join(__dirname, 'dist', 'web');
const CONTENT_SECURITY_POLICY = [
  "default-src 'self'",
  "script-src 'self' 'unsafe-inline'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "connect-src 'self'",
  "object-src 'none'",
  "base-uri 'none'",
  "frame-ancestors 'none'",
].join('; ');

protocol.registerSchemesAsPrivileged([
  { scheme: SCHEME, privileges: { standard: true, secure: true, supportFetchAPI: true } },
]);

function isEditorUrl(url) {
  return url.protocol === `${SCHEME}:` && url.host === HOST && !url.username && !url.password;
}

async function serveEditor(request) {
  const url = new URL(request.url);
  if (!isEditorUrl(url)) return new Response(null, { status: 404 });
  if (request.method !== 'GET') return new Response(null, { status: 405 });

  try {
    const pathname = decodeURIComponent(url.pathname);
    if (pathname.includes('\0') || !pathname.startsWith('/')) {
      return new Response(null, { status: 400 });
    }
    const path = resolve(WEB_ROOT, `.${pathname}`);
    if (path !== WEB_ROOT && !path.startsWith(`${WEB_ROOT}${sep}`)) {
      return new Response(null, { status: 404 });
    }

    // BrowserRouter handles the editor's URLs from the same entry document.
    const file = extname(basename(pathname)) ? path : join(WEB_ROOT, 'index.html');
    if (!(await stat(file)).isFile()) return new Response(null, { status: 404 });
    const response = await net.fetch(pathToFileURL(file).href);
    const headers = new Headers(response.headers);
    headers.set('Content-Security-Policy', CONTENT_SECURITY_POLICY);
    return new Response(response.body, { status: response.status, headers });
  } catch (error) {
    if (error instanceof URIError) return new Response(null, { status: 400 });
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR') {
      return new Response(null, { status: 404 });
    }
    console.error(error);
    return new Response(null, { status: 500 });
  }
}

function openExternal(url) {
  if (url.protocol === 'https:' || url.protocol === 'http:') {
    void shell.openExternal(url.href).catch(console.error);
  }
}

function createWindow() {
  const window = new BrowserWindow({
    width: 1440,
    height: 900,
    minWidth: 800,
    minHeight: 560,
    webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true },
  });

  window.webContents.on('will-navigate', (event, target) => {
    const url = new URL(target);
    if (isEditorUrl(url)) return;
    event.preventDefault();
    openExternal(url);
  });
  window.webContents.setWindowOpenHandler(({ url }) => {
    openExternal(new URL(url));
    return { action: 'deny' };
  });
  void window.loadURL(EDITOR_URL).catch(console.error);
}

app.whenReady().then(() => {
  protocol.handle(SCHEME, serveEditor);
  const allowPermission = (permission, origin) =>
    permission === 'clipboard-sanitized-write' && Boolean(origin) && isEditorUrl(new URL(origin));
  session.defaultSession.setPermissionCheckHandler((_, permission, origin) =>
    allowPermission(permission, origin),
  );
  session.defaultSession.setPermissionRequestHandler((contents, permission, callback) =>
    callback(allowPermission(permission, contents.getURL())),
  );
  Menu.setApplicationMenu(Menu.buildFromTemplate([
    { role: 'appMenu' }, { role: 'editMenu' }, { role: 'viewMenu' }, { role: 'windowMenu' },
  ]));
  createWindow();
  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
}).catch((error) => {
  console.error(error);
  app.exit(1);
});

const { app, BrowserWindow, Menu, net, protocol, session, shell } = require("electron");
const { stat } = require("node:fs/promises");
const { extname, join, resolve, sep } = require("node:path");
const { pathToFileURL } = require("node:url");

const SCHEME = "plinkfx-workbench";
const EDITOR_URL = `${SCHEME}://editor/`;
const WEB_ROOT = app.isPackaged ? join(__dirname, "web") : resolve(__dirname, "../site");
const CSP = [
  "default-src 'self'",
  "script-src 'self' 'wasm-unsafe-eval'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob:",
  "media-src 'self' blob:",
  // The bundled Vorbis encoder reads its embedded WASM through a data URL.
  "connect-src 'self' data:",
  "object-src 'none'",
  "base-uri 'none'",
  "frame-ancestors 'none'",
].join("; ");
const types = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".wav": "audio/wav",
  ".ogg": "audio/ogg",
  ".xml": "application/xml",
};

protocol.registerSchemesAsPrivileged([
  { scheme: SCHEME, privileges: { standard: true, secure: true, supportFetchAPI: true } },
]);

function isEditorUrl(url) {
  return url.protocol === `${SCHEME}:` && url.host === "editor" && !url.username && !url.password;
}

function editorLink(value) {
  if (typeof value !== "string" || value.length > EDITOR_URL.length + 24_000) return;
  try {
    const url = new URL(value);
    if (isEditorUrl(url) && (!url.pathname || url.pathname === "/") && !url.search && /^#sound=[A-Za-z0-9_-]+$/.test(url.hash)) {
      return EDITOR_URL + url.hash;
    }
  } catch {}
}

async function serveEditor(request) {
  const url = new URL(request.url);
  if (!isEditorUrl(url)) return new Response(null, { status: 404 });
  if (request.method !== "GET" && request.method !== "HEAD") return new Response(null, { status: 405 });
  try {
    const pathname = decodeURIComponent(url.pathname);
    if (pathname.includes("\0") || !pathname.startsWith("/")) return new Response(null, { status: 400 });
    const relative = "." + (pathname.endsWith("/") ? pathname + "index.html" : pathname);
    const path = resolve(WEB_ROOT, relative);
    if (!path.startsWith(WEB_ROOT + sep) || !(await stat(path)).isFile()) return new Response(null, { status: 404 });
    const file = await net.fetch(pathToFileURL(path).href, { method: request.method });
    const headers = new Headers(file.headers);
    headers.set("Content-Security-Policy", CSP);
    headers.set("X-Content-Type-Options", "nosniff");
    if (types[extname(path)]) headers.set("Content-Type", types[extname(path)]);
    return new Response(file.body, { status: file.status, headers });
  } catch (error) {
    if (error instanceof URIError) return new Response(null, { status: 400 });
    if (error.code === "ENOENT" || error.code === "ENOTDIR") return new Response(null, { status: 404 });
    console.error("加载本地页面失败", error);
    return new Response(null, { status: 500 });
  }
}

let window;
let ready = false;
let pendingLink = process.argv.map(editorLink).find(Boolean);

function acceptLink(raw) {
  const link = editorLink(raw);
  if (!link) return;
  pendingLink = link;
  if (ready) showWorkbench();
}

function openSource(url) {
  if (url.protocol === "https:" && url.host === "github.com" && url.pathname.startsWith("/maximilianfeix/plinkfx")) {
    void shell.openExternal(url.href).catch(console.error);
  }
}

function showWorkbench() {
  if (!window) {
    window = new BrowserWindow({
      width: 1440,
      height: 1000,
      minWidth: 720,
      minHeight: 560,
      title: "音效工作台",
      backgroundColor: "#f1f0ea",
      webPreferences: { contextIsolation: true, nodeIntegration: false, sandbox: true },
    });
    window.on("closed", () => { window = undefined; });
    window.webContents.on("will-navigate", (event, target) => {
      const url = new URL(target);
      if (isEditorUrl(url)) return;
      event.preventDefault();
      openSource(url);
    });
    window.webContents.setWindowOpenHandler(({ url }) => {
      openSource(new URL(url));
      return { action: "deny" };
    });
  }

  const target = pendingLink || (!window.webContents.getURL() && EDITOR_URL);
  pendingLink = undefined;
  if (target) void window.loadURL(target).catch((error) => {
    if (error.code !== "ERR_ABORTED") console.error("打开音效工作台失败", error);
  });
  if (window.isMinimized()) window.restore();
  window.focus();
}

app.setName("PlinkFX");
if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on("open-url", (event, url) => {
    event.preventDefault();
    acceptLink(url);
  });
  app.on("second-instance", (_event, argv) => {
    const link = argv.map(editorLink).find(Boolean);
    if (link) acceptLink(link);
    else if (ready) showWorkbench();
  });
  app.on("activate", () => {
    if (ready) showWorkbench();
  });
  app.on("window-all-closed", () => {
    if (process.platform !== "darwin") app.quit();
  });

  app.whenReady().then(() => {
    protocol.handle(SCHEME, serveEditor);
    session.defaultSession.setPermissionCheckHandler(() => false);
    session.defaultSession.setPermissionRequestHandler((_contents, _permission, callback) => callback(false));
    if (app.isPackaged) app.setAsDefaultProtocolClient(SCHEME);
    Menu.setApplicationMenu(Menu.buildFromTemplate([
      { label: "PlinkFX", submenu: [{ role: "about", label: "关于" }, { type: "separator" }, { role: "quit", label: "退出" }] },
      { label: "编辑", submenu: [
        { role: "undo", label: "撤销" }, { role: "redo", label: "重做" }, { type: "separator" },
        { role: "cut", label: "剪切" }, { role: "copy", label: "复制" }, { role: "paste", label: "粘贴" }, { role: "selectAll", label: "全选" },
      ] },
      { label: "显示", submenu: [
        { role: "reload", label: "重新载入" }, { role: "resetZoom", label: "实际大小" }, { role: "togglefullscreen", label: "切换全屏" },
      ] },
      { label: "窗口", submenu: [{ role: "minimize", label: "最小化" }, { role: "close", label: "关闭窗口" }] },
    ]));
    ready = true;
    showWorkbench();
  }).catch((error) => {
    console.error(error);
    app.exit(1);
  });
}

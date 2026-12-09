const fs = require('node:fs/promises');
const path = require('node:path');
const { execFile } = require('node:child_process');
const { BlockList, isIP } = require('node:net');
const { hostname } = require('node:os');
const { promisify } = require('node:util');
const Handlebars = require('handlebars');
const mime = require('./mime');
const { scanGames } = require('./game-library');

const publicRoot = path.resolve(__dirname, '../public/portal');
const defaultWorkspace = path.resolve(__dirname, '../..');
const deleteScript = path.join(defaultWorkspace, 'Skills/publish-game/scripts/delete_game.py');
const deletePrefix = '/_portal/games/';
const runFile = promisify(execFile);
const templatesRoot = path.resolve(__dirname, 'templates');
const pageSize = 6;
const localHostname = hostname().toLowerCase();
const localNetworks = new BlockList();
localNetworks.addSubnet('127.0.0.0', 8);
localNetworks.addSubnet('10.0.0.0', 8);
localNetworks.addSubnet('172.16.0.0', 12);
localNetworks.addSubnet('192.168.0.0', 16);
localNetworks.addSubnet('169.254.0.0', 16);
localNetworks.addAddress('::1', 'ipv6');
localNetworks.addSubnet('fc00::', 7, 'ipv6');
localNetworks.addSubnet('fe80::', 10, 'ipv6');
let compiled;

async function template() {
  if (!compiled) {
    compiled = (async () => {
      const engine = Handlebars.create();
      engine.registerPartial('card', await fs.readFile(path.join(templatesRoot, 'portal-card.html'), 'utf8'));
      return engine.compile(await fs.readFile(path.join(templatesRoot, 'portal.html'), 'utf8'));
    })().catch(error => { compiled = null; throw error; });
  }
  return compiled;
}

async function serveAsset(root, pathname, req, res) {
  if (!/^(?:[a-z0-9][a-z0-9._-]*\/)*[a-z0-9][a-z0-9._-]*$/i.test(pathname)) {
    res.writeHead(404).end();
    return;
  }
  try {
    const filename = path.resolve(root, pathname);
    const real = await fs.realpath(filename);
    if (!real.startsWith(root + path.sep) || !(await fs.stat(real)).isFile()) {
      res.writeHead(404).end();
      return;
    }
    const bytes = await fs.readFile(real);
    const contentType = mime.lookup(real);
    res.writeHead(200, {
      'Content-Type': mime.shouldAppendCharset(contentType) ? `${contentType}; charset=utf-8` : contentType,
      'Content-Length': bytes.length,
      'Cache-Control': 'no-cache',
      'X-Content-Type-Options': 'nosniff',
      ...(real.endsWith('.zip') ? { 'Content-Disposition': 'attachment; filename="aigameengine-icons.zip"' } : {}),
    });
    res.end(req.method === 'HEAD' ? undefined : bytes);
  } catch (error) {
    if (['ENOENT', 'ENOTDIR', 'EACCES', 'EPERM'].includes(error.code)) res.writeHead(404).end();
    else throw error;
  }
}

function isLocalAddress(address) {
  const ip = address?.split('%', 1)[0] || '';
  const family = isIP(ip);
  return family !== 0 && localNetworks.check(ip, `ipv${family}`);
}

function managementOrigin(req, root, workspace) {
  if (path.resolve(root) !== path.join(workspace, 'GameService/apps')) return null;
  if (!isLocalAddress(req.socket.remoteAddress)) return null;
  const host = req.headers.host;
  if (!/^(?:\[[0-9a-f:.]+\]|[a-z0-9.-]+)(?::\d+)?$/i.test(host || '')) return null;
  try {
    const url = new URL(`${req.socket.encrypted ? 'https' : 'http'}://${host}`);
    const name = url.hostname.replace(/^\[|\]$/g, '');
    // Accept IP literals and the server's own hostname to prevent DNS rebinding.
    if (name === 'localhost' || name === localHostname || isLocalAddress(name)) return url.origin;
  } catch {
    return null;
  }
  return null;
}

function sendJson(res, status, body, headers) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
    ...headers,
  }).end(JSON.stringify(body));
}

async function serveDeletion(req, res, slug, origin, workspace, indexPage) {
  if (req.method !== 'DELETE') {
    sendJson(res, 405, { error: '请求方式不受支持。' }, { Allow: 'DELETE' });
    return;
  }
  if (!origin || req.headers.origin !== origin) {
    sendJson(res, 403, { error: '请通过本机或局域网游戏库页面发起删除。' });
    return;
  }
  const gameId = req.headers['x-game-id'];
  if (!slug || slug.startsWith('.') || /[/\\\0]/.test(slug) || Buffer.byteLength(slug) > 255
      || typeof gameId !== 'string' || (gameId && !/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(gameId))) {
    sendJson(res, 400, { error: '游戏标识无效，请刷新页面。' });
    return;
  }
  try {
    const { stdout, stderr } = await runFile('python3', [
      '-B', deleteScript, `--workspace=${workspace}`, `--slug=${slug}`,
      `--game-id=${gameId}`, `--index-page=${indexPage}`,
    ]);
    if (stderr) console.error(stderr.trim());
    const { status = 200, ...result } = JSON.parse(stdout);
    sendJson(res, status, result);
  } catch (error) {
    console.error(error);
    sendJson(res, 500, { error: '删除失败，请检查游戏服务后重试。' });
  }
}

async function servePortal(root, req, res, { indexPage = 'index.html', workspace = defaultWorkspace } = {}) {
  let pathname;
  try {
    pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
  } catch {
    res.writeHead(400).end('Invalid URL');
    return true;
  }
  const iconsRoot = path.join(workspace, 'GameService/icons');
  const origin = managementOrigin(req, root, workspace);
  if (pathname.startsWith(deletePrefix)) {
    await serveDeletion(req, res, pathname.slice(deletePrefix.length), origin, workspace, indexPage);
    return true;
  }
  const assetRoot = pathname.startsWith('/_portal/') ? publicRoot : pathname.startsWith('/icons/') ? iconsRoot : null;
  if (pathname !== '/' && !assetRoot && pathname !== '/favicon.ico') return false;
  if (!['GET', 'HEAD'].includes(req.method)) {
    res.writeHead(405, { Allow: 'GET, HEAD' }).end();
    return true;
  }
  if (assetRoot || pathname === '/favicon.ico') {
    const filename = pathname === '/favicon.ico' ? 'site/favicon.ico' : pathname.replace(/^\/(?:_portal|icons)\//, '');
    await serveAsset(pathname === '/favicon.ico' ? iconsRoot : assetRoot, filename, req, res);
    return true;
  }
  const games = (await scanGames(root, { indexPage, iconsRoot })).map((game, id) => ({ ...game, id, eager: id < pageSize }));
  const render = await template();
  const html = render({
    count: games.length,
    games,
    canDelete: Boolean(origin),
    slots: Array.from({ length: pageSize }, (_, index) => ({ hidden: index + games.length >= pageSize })),
  });
  res.writeHead(200, {
    'Content-Type': 'text/html; charset=utf-8',
    'Content-Length': Buffer.byteLength(html),
    'Cache-Control': 'no-store',
    'X-Content-Type-Options': 'nosniff',
  });
  res.end(req.method === 'HEAD' ? undefined : html);
  return true;
}

module.exports = { servePortal };

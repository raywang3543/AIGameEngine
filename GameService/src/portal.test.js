const assert = require('node:assert/strict');
const { test } = require('node:test');
const http = require('node:http');
const fs = require('node:fs/promises');
const path = require('node:path');
const os = require('node:os');
const { servePortal } = require('./portal');

async function serverFixture(t, managed = false) {
  const temporary = await fs.mkdtemp(path.join(os.tmpdir(), 'fileserver-portal-'));
  const workspace = await fs.realpath(temporary);
  const root = managed ? path.join(workspace, 'GameService/apps') : workspace;
  const icons = path.join(workspace, 'GameService/icons');
  const product = path.join(workspace, 'Templates/product');
  if (managed) {
    await Promise.all([root, icons, product].map(directory => fs.mkdir(directory, { recursive: true })));
  }
  const server = http.createServer((req, res) => {
    servePortal(root, req, res, managed ? { workspace } : {}).then(handled => {
      if (!handled) res.writeHead(404).end('ordinary static route');
    }).catch(error => res.writeHead(500).end(String(error)));
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  t.after(async () => {
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
    await fs.rm(workspace, { recursive: true, force: true });
  });
  return { root, icons, product, url: `http://127.0.0.1:${server.address().port}` };
}

test('the home page escapes game text and sees new and removed deployments', async t => {
  const f = await serverFixture(t);
  let html = await (await fetch(f.url)).text();
  assert.match(html, />0款游戏<\/p>/);
  assert.doesNotMatch(html, /游戏库还空着/);
  assert.match(html, /id="library-empty">\s*<img src="\/_portal\/empty-library\.svg"[^>]+alt="">\s*<p>游戏库暂无游戏<\/p>/);
  assert.doesNotMatch(html, /class="game-card"|class="empty-slot"/);
  assert.match(html, /id="search"/);
  assert.doesNotMatch(html, /<h1>游戏库<\/h1>|选一个游戏，即刻开始。|局域网访问|浏览器即开即玩/);
  await fs.mkdir(path.join(f.root, 'new-game'));
  await fs.writeFile(path.join(f.root, 'new-game/index.html'), '<title>&lt;script&gt;evil()&lt;/script&gt;</title>');
  const response = await fetch(f.url);
  html = await response.text();
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('cache-control'), 'no-store');
  assert.match(html, />1款游戏<\/p>/);
  assert.match(html, /id="library-empty" hidden>/);
  assert.equal((html.match(/class="game-card"/g) || []).length, 1);
  assert.doesNotMatch(html, /data-featured/);
  assert.match(html, /&lt;script&gt;evil\(\)&lt;\/script&gt;/);
  assert.doesNotMatch(html, /<script>evil/);
  assert.equal(html.includes(new URL(f.url).host), false);
  assert.match(html, /href="\/new-game\/"/);
  assert.match(html, /<button class="remake"[^>]+disabled/);
  const gameId = '158ae2bd-8c79-4c21-8280-5e476d15910c';
  await fs.writeFile(path.join(f.root, 'new-game/.build-deployment.json'), JSON.stringify({ gameId, type: '3d' }));
  html = await (await fetch(f.url)).text();
  assert.ok(html.includes(`data-game-id="${gameId}"`));
  assert.match(html, /data-type="3d"/);
  assert.match(html, /3D · 网页游戏/);
  assert.match(html, /aria-label="开始游戏：/);
  assert.doesNotMatch(html, /<button class="remake"[^>]+disabled/);
  await fs.rm(path.join(f.root, 'new-game'), { recursive: true });
  assert.match(await (await fetch(f.url)).text(), />0款游戏<\/p>/);
});

test('root requests preserve method semantics and ordinary game routes', async t => {
  const f = await serverFixture(t);
  const head = await fetch(f.url, { method: 'HEAD' });
  assert.equal(head.status, 200);
  assert.equal(await head.text(), '');
  const post = await fetch(f.url, { method: 'POST' });
  assert.equal(post.status, 405);
  assert.equal(post.headers.get('allow'), 'GET, HEAD');
  const game = await fetch(f.url + '/snake-web/');
  assert.equal(await game.text(), 'ordinary static route');
});

test('icons, favicons, local fonts and ZIP downloads have correct responses', async t => {
  const f = await serverFixture(t);
  for (const [filename, type] of [
    ['/icons/site/icon.webp', 'image/webp'],
    ['/icons/site/favicon-32.png', 'image/png'],
    ['/favicon.ico', 'image/vnd.microsoft.icon'],
    ['/_portal/heading.ttf', 'font/ttf'],
    ['/_portal/portal.js', 'application/javascript'],
    ['/_portal/empty-library.svg', 'image/svg+xml'],
    ['/_portal/card-surface.webp', 'image/webp'],
    ['/_portal/empty-slot.webp', 'image/webp'],
    ['/_portal/icons.zip', 'application/zip'],
  ]) {
    const response = await fetch(f.url + filename);
    assert.equal(response.status, 200, filename);
    assert.equal(response.headers.get('content-type').split(';')[0], type, filename);
    assert.ok((await response.arrayBuffer()).byteLength > 0);
  }
  const zip = await fetch(f.url + '/_portal/icons.zip');
  assert.equal(zip.headers.get('content-disposition'), 'attachment; filename="sakuragame-icons.zip"');
});

test('hidden files, encoded traversal and missing assets return 404', async t => {
  const f = await serverFixture(t);
  for (const url of ['/icons/.DS_Store', '/icons/%2e%2e%2fpackage.json', '/_portal/missing.js', '/icons/site/']) {
    assert.equal((await fetch(f.url + url)).status, 404, url);
  }
});

test('larger libraries render every game in the scroll grid without pagination', async t => {
  const f = await serverFixture(t);
  for (let i = 0; i < 29; i++) {
    const directory = path.join(f.root, `game-${i}`);
    await fs.mkdir(directory);
    await fs.writeFile(path.join(directory, 'index.html'), `<title>Game ${i}</title>`);
  }
  const html = await (await fetch(f.url)).text();
  assert.match(html, />29款游戏<\/p>/);
  assert.equal((html.match(/class="game-card"/g) || []).length, 29);
  assert.doesNotMatch(html, /class="empty-slot"|id="page-controls"|上一页|下一页/);
});

test('games are ordered by latest publication and a republish moves a game to the start', async t => {
  const f = await serverFixture(t);
  for (let i = 1; i <= 4; i++) {
    const directory = path.join(f.root, `published-${i}`);
    await fs.mkdir(directory);
    await fs.writeFile(path.join(directory, 'index.html'), `<title>Game ${i}</title>`);
    await fs.writeFile(path.join(directory, '.build-deployment.json'), JSON.stringify({ publishedAt: `2026-01-0${i}T00:00:00Z` }));
  }
  function slugs(html) {
    assert.equal((html.match(/data-featured/g) || []).length, 1);
    assert.match(html, /<article class="game-card" data-featured[^>]+aria-labelledby="game-0"/);
    return [...html.matchAll(/href="\/(published-\d)\/"/g)].map(match => match[1]);
  }
  assert.deepEqual(slugs(await (await fetch(f.url)).text()), [
    'published-4', 'published-3', 'published-2', 'published-1',
  ]);
  await fs.writeFile(path.join(f.root, 'published-1/.build-deployment.json'), JSON.stringify({ publishedAt: '2026-01-05T00:00:00Z' }));
  assert.deepEqual(slugs(await (await fetch(f.url)).text()), [
    'published-1', 'published-4', 'published-3', 'published-2',
  ]);
});

test('deleting from the portal removes only the selected game and its index mappings', async t => {
  const f = await serverFixture(t, true);
  const slug = 'delete-me';
  const gameId = '158ae2bd-8c79-4c21-8280-5e476d15910c';
  const otherId = '71ca62a5-4d11-40fb-afa1-37377d83d15c';
  const index = path.join(f.product, 'index.json');
  for (const folder of [f.root, f.icons, f.product]) {
    await fs.mkdir(path.join(folder, slug));
    await fs.mkdir(path.join(folder, 'keep-me'));
  }
  await fs.writeFile(path.join(f.root, slug, 'index.html'), '<title>Delete me</title>');
  await fs.writeFile(path.join(f.root, slug, '.build-deployment.json'), JSON.stringify({ gameId }));
  await fs.writeFile(path.join(f.icons, slug, 'icon.png'), 'icon');
  await fs.writeFile(path.join(f.product, slug, 'source.txt'), 'source');
  await fs.writeFile(index, JSON.stringify({ [gameId]: slug, [otherId]: 'keep-me' }));

  const endpoint = `${f.url}/_portal/games/${slug}`;
  assert.match(await (await fetch(f.url)).text(), /class="delete-game"[^>]+data-slug="delete-me"/);
  assert.equal((await fetch(endpoint)).status, 405);
  assert.equal((await fetch(endpoint, { method: 'DELETE', headers: { Origin: 'https://other.invalid', 'X-Game-Id': gameId } })).status, 403);
  assert.equal((await fetch(endpoint, { method: 'DELETE', headers: { Origin: f.url, 'X-Game-Id': otherId } })).status, 409);
  const request = () => fetch(endpoint, { method: 'DELETE', headers: { Origin: f.url, 'X-Game-Id': gameId } });
  const response = await request();
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { cleanupPending: false });
  assert.equal((await request()).status, 404);
  for (const folder of [f.root, f.icons, f.product]) {
    const entries = await fs.readdir(folder);
    assert.deepEqual(entries.sort(), folder === f.product ? ['index.json', 'keep-me'] : ['keep-me']);
  }
  assert.deepEqual(JSON.parse(await fs.readFile(index, 'utf8')), { [otherId]: 'keep-me' });
  assert.doesNotMatch(await (await fetch(f.url)).text(), /Delete me/);
});

test('the delete endpoint refuses linked game data and supports unregistered games', async t => {
  const f = await serverFixture(t, true);
  const app = path.join(f.root, 'legacy');
  const archive = path.join(f.product, 'legacy');
  await fs.mkdir(app);
  await fs.writeFile(path.join(app, 'index.html'), '<title>Legacy</title>');
  await fs.symlink(app, archive, 'dir');
  const request = () => fetch(`${f.url}/_portal/games/legacy`, {
    method: 'DELETE', headers: { Origin: f.url, 'X-Game-Id': '' },
  });
  assert.equal((await request()).status, 409);
  assert.ok((await fs.stat(app)).isDirectory());
  await fs.unlink(archive);
  assert.equal((await request()).status, 200);
  await assert.rejects(fs.stat(app), { code: 'ENOENT' });
  await assert.rejects(fs.stat(path.join(f.product, 'index.json')), { code: 'ENOENT' });
});

test('LAN hosts can manage games through their own origin', async t => {
  const f = await serverFixture(t, true);
  const lanHost = `192.168.50.10:${new URL(f.url).port}`;
  const request = (pathname, headers, method = 'GET') => new Promise((resolve, reject) => {
    const req = http.request(f.url + pathname, { method, headers }, res => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', chunk => { body += chunk; });
      res.on('end', () => resolve({ status: res.statusCode, body }));
      res.on('error', reject);
    });
    req.on('error', reject);
    req.end();
  });

  assert.match((await request('/', { Host: lanHost })).body, /id="delete-dialog"/);
  assert.doesNotMatch((await request('/', { Host: 'other.invalid' })).body, /id="delete-dialog"/);

  const endpoint = '/_portal/games/missing';
  const headers = { Host: lanHost, 'X-Game-Id': '' };
  assert.equal((await request(endpoint, { ...headers, Origin: f.url }, 'DELETE')).status, 403);
  assert.equal((await request(endpoint, { ...headers, Origin: `http://${lanHost}` }, 'DELETE')).status, 404);
});

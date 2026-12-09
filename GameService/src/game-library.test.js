const assert = require('node:assert/strict');
const { test } = require('node:test');
const fs = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');
const { scanGames, htmlMetadata } = require('./game-library');

async function fixture(t) {
  const base = await fs.mkdtemp(path.join(os.tmpdir(), 'fileserver-library-'));
  t.after(() => fs.rm(base, { recursive: true, force: true }));
  const root = path.join(base, 'apps');
  const iconsRoot = path.join(base, 'icons');
  await fs.mkdir(root);
  await fs.mkdir(iconsRoot);
  return {
    root, iconsRoot,
    scan: () => scanGames(root, { iconsRoot }),
    async game(slug, html = '<title>A game</title>') {
      const directory = path.join(root, slug);
      await fs.mkdir(directory);
      await fs.writeFile(path.join(directory, 'index.html'), html);
      return directory;
    },
  };
}

test('only visible real directories with a regular index file are games', async t => {
  const f = await fixture(t);
  await f.game('game');
  await f.game('.staging');
  await fs.mkdir(path.join(f.root, 'assets'));
  await fs.writeFile(path.join(f.root, 'readme.txt'), 'not a game');
  await fs.symlink(path.join(f.root, 'game'), path.join(f.root, 'linked-game'));
  await fs.mkdir(path.join(f.root, 'linked-index'));
  await fs.symlink(path.join(f.root, 'game/index.html'), path.join(f.root, 'linked-index/index.html'));
  assert.deepEqual((await f.scan()).map(game => game.slug), ['game']);
});

test('new deployments and icons are discovered on the next request', async t => {
  const f = await fixture(t);
  assert.equal((await f.scan()).length, 0);
  const directory = await f.game('new-game', '<title>新游戏</title>');
  await fs.writeFile(path.join(directory, '.build-deployment.json'), '{"type":"3d"}');
  let [game] = await f.scan();
  assert.equal(game.title, '新游戏');
  assert.equal(game.type, '3d');
  assert.equal(game.icon, '/icons/site/icon.webp');
  await fs.mkdir(path.join(f.iconsRoot, 'new-game'));
  await fs.writeFile(path.join(f.iconsRoot, 'new-game/icon.png'), 'fixture');
  [game] = await f.scan();
  assert.equal(game.icon, '/icons/new-game/icon.png');
  await fs.rm(directory, { recursive: true });
  assert.equal((await f.scan()).length, 0);
});

test('metadata supports title entities and either meta attribute order', () => {
  assert.deepEqual(htmlMetadata('<title>A &amp; B &#x1f40d;</title><meta content="A &quot;game&quot;" NAME="description">'), {
    title: 'A & B 🐍', description: 'A "game"',
  });
  assert.equal(htmlMetadata('<meta name="description" content="another game">').description, 'another game');
});

test('game HTML and deployment metadata supply the card text and category', async t => {
  const f = await fixture(t);
  const directory = await f.game('demo', '<title>重点游戏</title><meta name="description" content="游戏说明">');
  await fs.writeFile(path.join(directory, '.build-deployment.json'), '{"type":"2d"}');
  const [game] = await f.scan();
  assert.equal(game.title, '重点游戏');
  assert.equal(game.description, '游戏说明');
  assert.equal(game.label, '2D · 网页游戏');
  assert.equal(game.search, '重点游戏 demo 游戏说明');
});

test('publication time overrides filesystem times; republishing reorders', async t => {
  const f = await fixture(t);
  const directories = {};
  for (const [slug, publishedAt] of [
    ['oldest', '2026-01-01T00:00:00Z'],
    ['middle', '2026-02-01T00:00:00Z'],
    ['newest', '2026-03-01T00:00:00Z'],
    ['second', '2026-02-15T00:00:00Z'],
  ]) {
    directories[slug] = await f.game(slug, `<title>${slug}</title>`);
    await fs.writeFile(path.join(directories[slug], '.build-deployment.json'), JSON.stringify({ publishedAt }));
  }
  const recent = new Date('2026-05-01T00:00:00Z');
  await fs.utimes(path.join(directories.oldest, 'index.html'), recent, recent);
  assert.deepEqual((await f.scan()).map(game => game.slug), ['newest', 'second', 'middle', 'oldest']);
  await fs.writeFile(path.join(directories.oldest, '.build-deployment.json'), JSON.stringify({ publishedAt: '2026-04-01T00:00:00Z' }));
  assert.deepEqual((await f.scan()).map(game => game.slug), ['oldest', 'newest', 'second', 'middle']);
});

test('legacy timestamps fall back to deployment marker, then index; ties use slug', async t => {
  const f = await fixture(t);
  const oldTime = new Date('2026-01-01T00:00:00Z');
  const newTime = new Date('2026-02-01T00:00:00Z');
  for (const [slug, markerContents] of [
    ['z-legacy', '{}'],
    ['a-invalid-time', '{"publishedAt":"invalid"}'],
    ['b-invalid-json', 'broken'],
    ['manual', null],
  ]) {
    const directory = await f.game(slug);
    await fs.utimes(path.join(directory, 'index.html'), oldTime, oldTime);
    if (markerContents !== null) {
      const marker = path.join(directory, '.build-deployment.json');
      await fs.writeFile(marker, markerContents);
      await fs.utimes(marker, newTime, newTime);
    }
  }
  const games = await f.scan();
  assert.deepEqual(games.map(game => game.slug), ['a-invalid-time', 'b-invalid-json', 'z-legacy', 'manual']);
  assert.equal(games[0].publishedAt, newTime.getTime());
  assert.equal(games[3].publishedAt, oldTime.getTime());
  await fs.mkdir(path.join(f.iconsRoot, 'manual'));
  await fs.writeFile(path.join(f.iconsRoot, 'manual/icon.png'), 'new icon');
  assert.deepEqual((await f.scan()).map(game => game.slug), games.map(game => game.slug));
});

test('invalid deployment metadata preserves access and uses default presentation', async t => {
  const f = await fixture(t);
  const directory = await f.game('game', '');
  for (const marker of ['incomplete', '[]', '{"type":"unknown"}']) {
    await fs.writeFile(path.join(directory, '.build-deployment.json'), marker);
    const [game] = await f.scan();
    assert.equal(game.title, 'game');
    assert.equal(game.type, '');
    assert.equal(game.label, '网页游戏');
  }
});

test('paths are encoded and markup remains ordinary text for the template', async t => {
  const f = await fixture(t);
  await f.game('中文 # game', '<title>&lt;script&gt;alert(1)&lt;/script&gt;</title>');
  const [game] = await f.scan();
  assert.equal(game.href, `/${encodeURIComponent('中文 # game')}/`);
  assert.equal(game.title, '<script>alert(1)</script>');
});

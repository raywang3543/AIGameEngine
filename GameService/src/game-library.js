const fs = require('node:fs/promises');
const path = require('node:path');

function plainText(value) {
  if (typeof value !== 'string') return '';
  return value.replace(/<[^>]*>/g, '').replace(/&(#x[\da-f]+|#\d+|amp|lt|gt|quot|apos|nbsp);/gi, (entity, code) => {
    const named = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'", nbsp: ' ' };
    if (code[0] !== '#') return named[code.toLowerCase()] || entity;
    const number = code[1].toLowerCase() === 'x'
      ? Number.parseInt(code.slice(2), 16) : Number.parseInt(code.slice(1), 10);
    return number > 0 && number <= 0x10ffff ? String.fromCodePoint(number) : '';
  }).replace(/\s+/g, ' ').trim().slice(0, 500);
}

async function readJson(filename) {
  try {
    const value = JSON.parse(await fs.readFile(filename, 'utf8'));
    return value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  } catch {
    return {};
  }
}

async function isFile(filename) {
  try {
    return (await fs.lstat(filename)).isFile();
  } catch {
    return false;
  }
}

async function legacyPublishedAt(filename, fallback) {
  try {
    const stat = await fs.lstat(filename);
    return stat.isFile() ? stat.mtimeMs : fallback;
  } catch (error) {
    if (['ENOENT', 'ENOTDIR', 'EACCES', 'EPERM'].includes(error.code)) return fallback;
    throw error;
  }
}

function htmlMetadata(html) {
  const title = plainText(html.match(/<title\b[^>]*>([\s\S]*?)<\/title>/i)?.[1]);
  let description = '';
  for (const tag of html.match(/<meta\b[^>]*>/gi) || []) {
    const attributes = {};
    for (const match of tag.matchAll(/([\w-]+)\s*=\s*(["'])([\s\S]*?)\2/g)) {
      attributes[match[1].toLowerCase()] = match[3];
    }
    if (attributes.name?.toLowerCase() === 'description') {
      description = plainText(attributes.content);
      break;
    }
  }
  return { title, description };
}

async function scanGames(root, { iconsRoot, indexPage = 'index.html' } = {}) {
  iconsRoot ||= path.resolve(__dirname, '../icons');
  const entries = await fs.readdir(root, { withFileTypes: true });
  const candidates = entries.filter(entry => entry.isDirectory() && !entry.name.startsWith('.'));
  const results = await Promise.all(candidates.map(async (entry) => {
    // A deployment can be atomically replaced while the home page is loading.
    try {
      const slug = entry.name;
      const directory = path.join(root, slug);
      const index = path.join(directory, indexPage);
      if (!await isFile(index)) return null;
      const handle = await fs.open(index, 'r');
      let html;
      let indexModifiedAt;
      try {
        indexModifiedAt = (await handle.stat()).mtimeMs;
        const buffer = Buffer.alloc(128 * 1024);
        const { bytesRead } = await handle.read(buffer, 0, buffer.length, 0);
        html = buffer.subarray(0, bytesRead).toString('utf8');
      } finally {
        await handle.close();
      }
      const metadata = htmlMetadata(html);
      const markerPath = path.join(directory, '.build-deployment.json');
      const marker = await readJson(markerPath);
      const recordedTime = typeof marker.publishedAt === 'string' ? Date.parse(marker.publishedAt) : NaN;
      // Older deployments have no timestamp; their marker records deployment more
      // accurately than index.html, whose build time may be preserved when copied.
      const publishedAt = Number.isFinite(recordedTime)
        ? recordedTime : await legacyPublishedAt(markerPath, indexModifiedAt);
      const type = ['2d', '3d'].includes(marker.type) ? marker.type : '';
      const title = metadata.title || slug;
      const description = metadata.description || '在浏览器中打开这个游戏。';
      const iconDirectory = path.join(iconsRoot, slug);
      let icon = '/icons/site/icon.webp';
      for (const filename of ['icon.webp', 'icon.png', 'icon.svg', 'icon.jpg']) {
        if (await isFile(path.join(iconDirectory, filename))) {
          icon = `/icons/${encodeURIComponent(slug)}/${filename}`;
          break;
        }
      }
      return {
        slug, title, description, type, icon, publishedAt,
        gameId: typeof marker.gameId === 'string' && /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(marker.gameId) ? marker.gameId : '',
        label: type ? `${type.toUpperCase()} · 网页游戏` : '网页游戏',
        href: `/${encodeURIComponent(slug)}/`,
        search: [title, slug, description].join(' ').toLocaleLowerCase(),
      };
    } catch (error) {
      if (['ENOENT', 'ENOTDIR', 'EACCES', 'EPERM'].includes(error.code)) return null;
      throw error;
    }
  }));
  return results.filter(Boolean).sort((a, b) => b.publishedAt - a.publishedAt || a.slug.localeCompare(b.slug));
}

module.exports = { scanGames, htmlMetadata };

import { execFileSync } from 'node:child_process';
import { cp, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { packager } from '@electron/packager';

const here = import.meta.dirname;
const root = resolve(here, '../..');
const editor = resolve(here, '../editor');
const manifest = JSON.parse(await readFile(join(here, 'package.json'), 'utf8'));
const { productName: name, version, license, main, devDependencies } = manifest;

if (process.platform !== 'darwin') throw new Error('Run this packaging command on macOS.');

const stage = await mkdtemp(join(tmpdir(), 'behaviortrees-desktop-'));
try {
  execFileSync('pnpm', ['run', 'build'], { cwd: here, stdio: 'inherit' });
  await cp(join(here, 'dist', 'web'), join(stage, 'web'), { recursive: true });

  await writeFile(join(stage, 'package.json'), JSON.stringify({
    name: 'behaviortrees-desktop', productName: name, version, license, main,
  }, null, 2));
  await cp(join(here, main), join(stage, main));
  await cp(join(editor, 'LICENSE'), join(stage, 'LICENSE'));
  await cp(join(editor, 'LICENSE-MIT'), join(stage, 'LICENSE-MIT'));
  const icon = join(stage, 'app.icns');
  execFileSync('sips', ['-s', 'format', 'icns', join(root, 'logo.png'), '--out', icon], {
    stdio: 'inherit',
  });

  const bundles = await packager({
    dir: stage,
    out: join(here, 'dist'),
    name,
    platform: 'darwin',
    arch: process.arch,
    electronVersion: devDependencies.electron,
    appBundleId: 'org.behaviortrees.localeditor',
    icon,
    asar: true,
    prune: false,
    overwrite: true,
  });
  for (const path of bundles) {
    const bundle = join(path, `${name}.app`);
    execFileSync('codesign', ['--force', '--deep', '--sign', '-', bundle], { stdio: 'inherit' });
    execFileSync('codesign', ['--verify', '--deep', '--strict', bundle], { stdio: 'inherit' });
    console.log(bundle);
  }
} finally {
  await rm(stage, { force: true, recursive: true });
}

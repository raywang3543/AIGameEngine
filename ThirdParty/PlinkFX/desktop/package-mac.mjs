import { execFileSync } from "node:child_process";
import { cp, mkdtemp, readFile, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { packager } from "@electron/packager";

const here = dirname(fileURLToPath(import.meta.url));
const root = resolve(here, "..");
const { version, devDependencies } = JSON.parse(await readFile(join(root, "package.json"), "utf8"));

if (process.platform !== "darwin") throw new Error("请在 macOS 上构建应用包。");

execFileSync("npm", ["run", "gallery:build"], { cwd: root, stdio: "inherit" });

const stage = await mkdtemp(join(tmpdir(), "plinkfx-workbench-"));
try {
  const manifest = JSON.parse(await readFile(join(here, "package.json"), "utf8"));
  await writeFile(join(stage, "package.json"), JSON.stringify({ ...manifest, version, license: "MIT" }));
  await cp(join(here, "main.cjs"), join(stage, "main.cjs"));
  await cp(join(root, "site"), join(stage, "web"), { recursive: true });
  for (const file of ["LICENSE", "LICENSE-SOUNDS"]) await cp(join(root, file), join(stage, file));
  await cp(join(root, "node_modules/@audio/encode-ogg/LICENSE"), join(stage, "LICENSE-OGG"));

  const png = join(stage, "icon.png");
  const icon = join(stage, "icon.icns");
  execFileSync("sips", ["-z", "512", "512", join(root, "brand/favicon/apple-touch-icon.png"), "--out", png]);
  execFileSync("sips", ["-s", "format", "icns", png, "--out", icon]);

  const bundles = await packager({
    dir: stage,
    out: join(root, "out", "desktop"),
    name: "PlinkFX",
    platform: "darwin",
    arch: process.arch,
    electronVersion: devDependencies.electron,
    appBundleId: "org.plinkfx.localworkbench",
    protocols: [{ name: "PlinkFX Workbench", schemes: ["plinkfx-workbench"] }],
    icon,
    asar: true,
    prune: false,
    overwrite: true,
  });

  for (const output of bundles) {
    const bundle = join(output, "PlinkFX.app");
    execFileSync("codesign", ["--force", "--deep", "--sign", "-", bundle], { stdio: "inherit" });
    execFileSync("codesign", ["--verify", "--deep", "--strict", bundle], { stdio: "inherit" });
    console.log(bundle);
  }
} finally {
  await rm(stage, { recursive: true, force: true });
}

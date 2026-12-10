import { readFile } from "node:fs/promises";
import { expect, test, type Page } from "@playwright/test";
import catalog from "../library/catalog.gen.json" with { type: "json" };
import { edit, NEUTRAL } from "../gallery/edit.ts";
import { get, render, wav } from "../src/index.ts";
import { encodeWorkbenchHash } from "../src/workbench-link.ts";

const row = (page: Page, name: string) => page.locator(`.sound-row[data-name="${name}"]`);
const editor = (page: Page) => page.locator("#p-name");
const category = (page: Page, label: string) => page.getByRole("button", { name: label, exact: true });

test.beforeEach(async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  page.on("console", (message) => {
    if (message.type() === "error") errors.push(message.text());
  });
  (page as Page & { galleryErrors: string[] }).galleryErrors = errors;
});

test.afterEach(({ page }) => {
  expect((page as Page & { galleryErrors: string[] }).galleryErrors).toEqual([]);
});

test("the Chinese workbench renders one waveform and browses the whole catalogue", async ({ page }) => {
  await page.goto("./");
  await expect(page).toHaveTitle("音效工作台");
  await expect(category(page, "拾取")).toHaveAttribute("aria-pressed", "true");
  await expect(page.locator(".sound-row")).toHaveCount(19);
  await expect(page.locator("canvas")).toHaveCount(1);
  await expect(row(page, "coin")).toHaveText(/金币/);
  await expect(row(page, "coin")).toHaveAttribute("aria-current", "true");

  await category(page, "全部").click();
  await expect(page.locator(".sound-row")).toHaveCount(catalog.sounds.length);
  const labels = await page.locator(".sound-name").allTextContents();
  expect(labels.every((name) => /[\p{Script=Han}]/u.test(name) && name !== "未命名音效")).toBe(true);

  await page.getByText("更多分类", { exact: true }).click();
  await category(page, "自然").click();
  await expect(page.locator(".sound-row")).toHaveCount(12);
  await expect(page.locator("#category-more-label")).toHaveText("自然");
  await expect(page.locator("#category-more")).not.toHaveAttribute("open");
});

test("search filters Chinese names and keyboard navigation selects a sound", async ({ page }) => {
  await page.goto("./");
  const search = page.getByRole("searchbox", { name: "搜索音效" });
  await search.fill("金币");
  await expect(page.locator(".sound-row")).toHaveCount(4);
  await row(page, "coin").focus();
  await page.keyboard.press("ArrowDown");
  await expect(editor(page)).toHaveText("柔和金币");
  await expect(row(page, "coin-soft")).toBeFocused();

  await search.fill("不存在的音效");
  await expect(page.getByText("没有找到音效")).toBeVisible();
  await search.press("Escape");
  await expect(page.locator(".sound-row")).toHaveCount(19);
});

test("preview starts a Web Audio buffer and can stop a loop", async ({ page }) => {
  await page.addInitScript(() => {
    const start = AudioBufferSourceNode.prototype.start;
    AudioBufferSourceNode.prototype.start = function (...args) {
      start.apply(this, args);
      document.documentElement.dataset.preview = this.loop ? "loop" : "once";
      document.documentElement.dataset.previewState = this.context.state;
    };
  });
  await page.goto("./");
  await row(page, "coin").click();
  await expect(page.locator("html")).toHaveAttribute("data-preview", "once");
  await expect(page.locator("html")).toHaveAttribute("data-preview-state", "running");

  await page.goto("./#rain-loop");
  await row(page, "rain-loop").click();
  await expect(page.locator("html")).toHaveAttribute("data-preview", "loop");
  await expect(row(page, "rain-loop")).toHaveClass(/is-playing/);
  await page.getByRole("button", { name: "停止试听：持续雨声" }).click();
  await expect(row(page, "rain-loop")).not.toHaveClass(/is-playing/);
  await expect(page.getByRole("button", { name: "试听", exact: true })).toBeVisible();
});

test("all five controls, fixed variants, random variants and reset work", async ({ page }) => {
  await page.goto("./");
  const adjustments = [
    ["pitch", "5", "+5 半音"],
    ["length", "1.5", "1.50×"],
    ["tone", "-0.5", "-0.50"],
    ["space", "0.35", "35%"],
    ["crush", "8", "8 位"],
  ];
  for (const [key, value, label] of adjustments) {
    await page.locator(`input[name="${key}"]`).fill(value);
    await expect(page.locator(`#v-${key}`)).toHaveText(label);
  }

  await page.getByRole("button", { name: "变体 3", exact: true }).click();
  await expect(page).toHaveURL(/v=2$/);
  await expect(page.getByRole("button", { name: "变体 3", exact: true })).toHaveAttribute("aria-pressed", "true");
  await page.getByRole("button", { name: "随机变体" }).click();
  await expect(page.getByRole("button", { name: "随机变体" })).toHaveAttribute("aria-pressed", "true");

  await page.getByRole("button", { name: "重置" }).click();
  for (const [key] of adjustments) {
    const neutral = NEUTRAL[key as keyof typeof NEUTRAL];
    await expect(page.locator(`input[name="${key}"]`)).toHaveValue(String(neutral));
  }
  await expect(page.locator("#wave")).toHaveAccessibleName("金币的波形");
});

test("WAV and Vorbis exports both carry the edited sound and selected variant", async ({ page }) => {
  await page.goto("./#coin?p=5&l=1.5&v=2");
  const wavRequest = page.waitForEvent("download");
  await page.getByRole("button", { name: "导出 WAV" }).click();
  const wavDownload = await wavRequest;
  const wavBytes = await readFile(await wavDownload.path());
  expect(wavDownload.suggestedFilename()).toBe("金币-变体3-已调音.wav");
  const expected = render(edit(get("coin"), { ...NEUTRAL, pitch: 5, length: 1.5 }), { sampleRate: 48000, seed: 2 });
  expect(wavBytes.equals(Buffer.from(wav(expected, 48000)))).toBe(true);

  const oggRequest = page.waitForEvent("download");
  await page.getByRole("button", { name: "导出 OGG" }).click();
  const oggDownload = await oggRequest;
  const oggBytes = await readFile(await oggDownload.path());
  expect(oggDownload.suggestedFilename()).toBe("金币-变体3-已调音.ogg");
  expect(oggBytes.toString("ascii", 0, 4)).toBe("OggS");
  const header = oggBytes.indexOf(Buffer.from("\x01vorbis", "latin1"));
  expect(header).toBeGreaterThan(0);
  expect(oggBytes.readUInt8(header + 11)).toBe(1);
  expect(oggBytes.readUInt32LE(header + 12)).toBe(48000);

  const decoded = await page.evaluate(async (base64) => {
    const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
    const audio = await new OfflineAudioContext(1, 1, 48000).decodeAudioData(bytes.buffer);
    return { length: audio.length, channels: audio.numberOfChannels, nonSilent: audio.getChannelData(0).some((sample) => Math.abs(sample) > 0.07) };
  }, oggBytes.toString("base64"));
  expect(decoded).toEqual({ length: expected.length, channels: 1, nonSilent: true });
  await expect(page.getByRole("button", { name: "导出 OGG" })).toBeEnabled();
});

test("the mobile editor and both export buttons fit a narrow screen", async ({ page }) => {
  await page.setViewportSize({ width: 320, height: 800 });
  await page.goto("./");
  await row(page, "coin").click();
  await expect(editor(page)).toHaveText("金币");
  await page.getByRole("button", { name: "导出 OGG" }).scrollIntoViewIfNeeded();
  await expect(page.getByRole("button", { name: "导出 OGG" })).toBeInViewport();
  await expect(page.getByRole("button", { name: "导出 WAV" })).toBeInViewport();
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(320);
});

test("legacy sound links and the demo game still open", async ({ page }) => {
  await page.goto("./s/coin/?p=5");
  await expect(page).toHaveURL(/#coin\?p=5$/);
  await expect(page.locator("#v-pitch")).toHaveText("+5 半音");

  await page.goto("./game.html");
  await expect(page).toHaveTitle(/金币跑酷/);
  await page.getByLabel("金币跑酷").click();
  await expect.poll(() => page.evaluate(() => (window as any).plinkrun.state()), { timeout: 6000 }).toBe("run");
});

test("local editor links restore a recipe and respond to another link in the same tab", async ({ page }) => {
  const sound = { layers: [{ wave: "triangle", freq: 1100, d: 0.12 }], gain: 0.4 } as const;
  const hash = encodeWorkbenchHash({ sound, title: "清脆金币", knobs: { pitch: 5, length: 1.5 }, variant: 2 });
  await page.goto("./" + hash);
  await expect(editor(page)).toHaveText("清脆金币");
  await expect(page.locator("#v-pitch")).toHaveText("+5 半音");
  await expect(page.locator("#v-length")).toHaveText("1.50×");
  await expect(page.getByRole("button", { name: "变体 3", exact: true })).toHaveAttribute("aria-pressed", "true");

  const queued = page.waitForEvent("download");
  await page.getByRole("button", { name: "导出 WAV" }).click();
  const file = await queued;
  const bytes = await readFile(await file.path());
  const source = { layers: [{ wave: "triangle" as const, freq: 1100, d: 0.12 }], gain: 0.4 };
  const samples = render(edit(source, { ...NEUTRAL, pitch: 5, length: 1.5 }), { sampleRate: 48000, seed: 2 });
  expect(file.suggestedFilename()).toBe("清脆金币-变体3-已调音.wav");
  expect(bytes.equals(Buffer.from(wav(samples, 48000)))).toBe(true);

  await page.locator('input[name="pitch"]').fill("7");
  await expect(page.locator("#v-pitch")).toHaveText("+7 半音");
  await page.reload();
  await expect(editor(page)).toHaveText("清脆金币");
  await expect(page.locator("#v-pitch")).toHaveText("+7 半音");

  await page.evaluate((fragment) => { location.hash = fragment; }, encodeWorkbenchHash({ sound: "jump", knobs: { pitch: -2 } }));
  await expect(editor(page)).toHaveText("跳跃");
  await expect(page.locator("#v-pitch")).toHaveText("-2 半音");

  await page.evaluate(() => { location.hash = "#sound=invalid!"; });
  await expect(page.getByRole("alert")).toContainText("无法打开这个音效链接");
  await expect(editor(page)).toHaveText("跳跃");
});

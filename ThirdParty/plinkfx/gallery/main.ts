import { context, get, render, wav, type Sound } from "../src/index.ts";
import catalog from "../library/catalog.gen.json" with { type: "json" };
import { edit, isNeutral, NEUTRAL, type Knobs } from "./edit.ts";
import { decodeWorkbenchHash, encodeWorkbenchHash, WORKBENCH_FRAGMENT_PREFIX } from "../src/workbench-link.ts";
import { categoryLabels, pickupOrder, soundLabel, type Category } from "./zh-cn.ts";
import "./style.css";

type Item = (typeof catalog.sounds)[number];
const $ = <T extends Element = HTMLElement>(selector: string, root: ParentNode = document) => root.querySelector<T>(selector)!;
const items = catalog.sounds;
const byName = new Map(items.map((item) => [item.name, item]));
const primaryTabs: readonly Category[] = ["all", "ui", "pickup", "jump", "hit", "explosion", "powerup", "footstep"];
const otherTabs = (Object.keys(categoryLabels) as Category[]).filter((category) => !primaryTabs.includes(category));
const pickupRanks = new Map<string, number>(pickupOrder.map((name, index) => [name, index]));
const pickupItems = items.filter((item) => item.cat === "pickup").sort(
  (a, b) => (pickupRanks.get(a.name) ?? pickupOrder.length) - (pickupRanks.get(b.name) ?? pickupOrder.length),
);
const hashKeys: Record<keyof Knobs, string> = { pitch: "p", length: "l", tone: "t", space: "s", crush: "c" };
const knobKeys = Object.keys(hashKeys) as (keyof Knobs)[];

const tabs = $("#category-tabs");
const categoryMenu = $<HTMLDetailsElement>("#category-more");
const menuLabel = $("#category-more-label");
const menuOptions = $("#category-options");
const search = $<HTMLInputElement>("#search");
const list = $("#sound-list");
const empty = $("#empty");
const count = $("#count");
const editorTitle = $("#p-name");
const sliders = Array.from(document.querySelectorAll<HTMLInputElement>(".parameter input"));
const takeButtons = Array.from(document.querySelectorAll<HTMLButtonElement>("[data-take]"));
const playButton = $<HTMLButtonElement>("#p-play");
const rollButton = $<HTMLButtonElement>("#p-roll");
const resetButton = $<HTMLButtonElement>("#p-reset");
const waveCanvas = $<HTMLCanvasElement>("#wave");
const waveTime = $("#wave-time");
const exportError = $("#export-error");
const live = $("#sr-status");
const exportButtons = [$<HTMLButtonElement>("#p-ogg"), $<HTMLButtonElement>("#p-wav")];
const sampleRate = 48000;

type CustomSound = { title: string; sound: Sound };

function readHash(): { item?: Item; custom?: CustomSound; knobs: Knobs; seed: number; invalid?: boolean } {
  if (location.hash.startsWith(WORKBENCH_FRAGMENT_PREFIX)) {
    try {
      const data = decodeWorkbenchHash(location.hash);
      if (typeof data.sound !== "string") {
        return { custom: { title: data.title ?? "自定义音效", sound: data.sound }, knobs: data.knobs, seed: data.variant };
      }
      const item = byName.get(data.sound);
      if (!item) throw new Error("Unknown catalogue sound.");
      return {
        item,
        custom: data.title ? { title: data.title, sound: get(item.name) } : undefined,
        knobs: data.knobs,
        seed: data.variant,
      };
    } catch {
      return { knobs: { ...NEUTRAL }, seed: 0, invalid: true };
    }
  }
  const [name, query] = location.hash.slice(1).split("?");
  const params = new URLSearchParams(query);
  const knobs: Knobs = { ...NEUTRAL };

  for (const input of sliders) {
    const key = input.name as keyof Knobs;
    const raw = params.get(hashKeys[key]);
    if (raw === null || !Number.isFinite(Number(raw))) continue;
    const min = Number(input.min);
    const max = Number(input.max);
    const step = Number(input.step);
    const value = min + Math.round((Number(raw) - min) / step) * step;
    knobs[key] = Number(Math.min(max, Math.max(min, value)).toFixed(2));
  }

  const variant = Number(params.get("v"));
  return { item: byName.get(name), knobs, seed: Number.isSafeInteger(variant) && variant >= 0 ? variant : 0 };
}

const initial = readHash();
let current = initial.item ?? byName.get("coin")!;
let custom = initial.custom;
let knobs = initial.knobs;
let seed = initial.seed;
let category: Category = initial.item ? (initial.item.cat as Category) : "pickup";
let editedSound: Sound;
let waveData: Float32Array;
let waveDuration = 0;
let waveInterval = 0.2;
let rendered: { sound: Sound; seed: number; samples: Float32Array; audio?: AudioBuffer } | undefined;
let preview: { node: AudioBufferSourceNode; start: number } | undefined;
let playRequest = 0;
let playbackFrame = 0;
let knobTimer = 0;
const currentTitle = () => custom?.title ?? soundLabel(current.name);

function currentRender() {
  if (rendered?.sound !== editedSound || rendered.seed !== seed) {
    rendered = { sound: editedSound, seed, samples: render(editedSound, { sampleRate, seed }) };
  }
  return rendered;
}

function updateHash() {
  if (custom) {
    const hash = encodeWorkbenchHash({ sound: custom.sound, title: custom.title, knobs, variant: seed });
    if (location.hash !== hash) history.replaceState(null, "", hash);
    return;
  }
  const params = new URLSearchParams();
  for (const key of knobKeys) {
    if (knobs[key] !== NEUTRAL[key]) params.set(hashKeys[key], String(knobs[key]));
  }
  if (seed) params.set("v", String(seed));
  const hash = "#" + current.name + (params.size ? "?" + params : "");
  if (location.hash !== hash) history.replaceState(null, "", hash);
}

function categoryButton(key: Category, tab: boolean) {
  const button = document.createElement("button");
  button.type = "button";
  button.dataset.category = key;
  button.className = tab ? "category-tab" : "";
  button.textContent = categoryLabels[key];
  return button;
}

const tabButtons = primaryTabs.map((key) => categoryButton(key, true));
const menuButtons = otherTabs.map((key) => categoryButton(key, false));
tabs.append(...tabButtons);
menuOptions.append(...menuButtons);

function renderCategories() {
  for (const button of [...tabButtons, ...menuButtons]) {
    button.setAttribute("aria-pressed", String(button.dataset.category === category));
  }
  const overflow = otherTabs.includes(category);
  menuLabel.textContent = overflow ? categoryLabels[category] : "更多分类";
  categoryMenu.classList.toggle("is-selected", overflow);
}

function renderList() {
  const words = search.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
  const base = category === "pickup" ? pickupItems : items;
  const results = base.filter((item) => {
    if (category !== "all" && item.cat !== category) return false;
    const text = `${soundLabel(item.name)} ${categoryLabels[item.cat as Category]} ${item.name} ${item.desc}`.toLowerCase();
    return words.every((word) => text.includes(word));
  });

  const rows = document.createDocumentFragment();
  for (const item of results) {
    const entry = document.createElement("li");
    const button = document.createElement("button");
    button.type = "button";
    button.className = "sound-row";
    button.dataset.name = item.name;
    button.innerHTML = '<span class="row-play" aria-hidden="true"><svg class="icon"><use href="#icon-play"/></svg></span><span class="sound-name"></span><span class="sound-duration"></span>';
    $(".sound-name", button).textContent = soundLabel(item.name);
    $(".sound-duration", button).textContent = `${item.m.duration.toFixed(2)} 秒`;
    entry.append(button);
    rows.append(entry);
  }
  list.replaceChildren(rows);
  list.scrollTop = 0;
  empty.hidden = results.length > 0;
  count.textContent = `${results.length} 个音效`;
  updateSelectedRow();
  updatePlaybackControls();
}

function updateSelectedRow() {
  list.querySelector("[aria-current]")?.removeAttribute("aria-current");
  if (!custom) list.querySelector(`[data-name="${current.name}"]`)?.setAttribute("aria-current", "true");
}

function formatValue(key: keyof Knobs, value: number) {
  switch (key) {
    case "pitch": return `${value > 0 ? "+" : ""}${value} 半音`;
    case "length": return `${value.toFixed(2)}×`;
    case "tone": return value === 0 ? "0" : `${value > 0 ? "+" : ""}${value.toFixed(2)}`;
    case "space": return `${Math.round(value * 100)}%`;
    case "crush": return `${value} 位`;
  }
}

function renderEditor() {
  const base = custom?.sound ?? get(current.name);
  editedSound = isNeutral(knobs) ? base : edit(base, knobs);
  editorTitle.textContent = currentTitle();
  waveCanvas.setAttribute("aria-label", `${currentTitle()}的波形`);
  for (const button of takeButtons) button.setAttribute("aria-pressed", String(Number(button.dataset.take) === seed));
  rollButton.setAttribute("aria-pressed", String(seed > 3));

  for (const input of sliders) {
    const key = input.name as keyof Knobs;
    input.value = String(knobs[key]);
    input.style.setProperty("--fill", `${((knobs[key] - Number(input.min)) / (Number(input.max) - Number(input.min))) * 100}%`);
    $(`#v-${key}`).textContent = formatValue(key, knobs[key]);
  }
  updateHash();
  scheduleWave();
}

let waveFrame = 0;
function scheduleWave() {
  if (waveFrame) return;
  waveFrame = requestAnimationFrame(() => {
    waveFrame = 0;
    waveData = currentRender().samples;
    waveDuration = waveData.length / sampleRate;
    const target = waveDuration / 3;
    const scale = 10 ** Math.floor(Math.log10(target));
    const unit = target / scale;
    waveInterval = (unit < 1.5 ? 1 : unit < 3.5 ? 2 : unit < 7.5 ? 5 : 10) * scale;
    renderTimeline();
    drawWave();
  });
}

function renderTimeline() {
  const labels: HTMLSpanElement[] = [];
  const decimals = waveInterval < 0.01 ? 3 : 2;
  for (let time = 0; time <= waveDuration; time += waveInterval) {
    const label = document.createElement("span");
    label.style.left = `${(time / waveDuration) * 100}%`;
    label.textContent = time.toFixed(decimals);
    labels.push(label);
  }
  if (labels.length) labels[labels.length - 1].append(" 秒");
  waveTime.replaceChildren(...labels);
}

let waveBars: Float32Array | undefined;
let barsSource: Float32Array | undefined;
function drawWave(progress = -1) {
  const width = waveCanvas.clientWidth;
  const height = waveCanvas.clientHeight;
  if (!waveData?.length || !width || !height) return;
  const ratio = Math.min(devicePixelRatio || 1, 2);
  const pxWidth = Math.round(width * ratio);
  const pxHeight = Math.round(height * ratio);
  if (waveCanvas.width !== pxWidth) waveCanvas.width = pxWidth;
  if (waveCanvas.height !== pxHeight) waveCanvas.height = pxHeight;
  const ctx = waveCanvas.getContext("2d")!;
  ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
  ctx.clearRect(0, 0, width, height);

  const barCount = Math.max(18, Math.round(width / 7.3));
  if (barsSource !== waveData || waveBars?.length !== barCount) {
    const peaks = new Float32Array(barCount);
    let highest = 0;
    for (let i = 0; i < waveData.length; i++) {
      const index = Math.floor(i * barCount / waveData.length);
      const value = Math.abs(waveData[i]);
      peaks[index] = Math.max(peaks[index], value);
      highest = Math.max(highest, value);
    }
    waveBars = peaks.map((value) => Math.sqrt(value / Math.max(highest, 1e-6)));
    barsSource = waveData;
  }

  ctx.fillStyle = "#30475f";
  for (let time = 0; time < waveDuration; time += waveInterval / 2) {
    ctx.fillRect(Math.floor(time / waveDuration * width), 0, 1, height);
  }
  ctx.fillStyle = "#2a425c";
  ctx.fillRect(0, Math.floor(height / 2), width, 1);

  const step = width / barCount;
  const barWidth = Math.min(4.5, step * 0.62);
  for (let i = 0; i < barCount; i++) {
    const barHeight = Math.max(1, waveBars![i] * height * 0.91);
    ctx.fillStyle = progress >= 0 && i / barCount < progress ? "#b2f5ff" : "#55dcf7";
    ctx.beginPath();
    ctx.roundRect(i * step, (height - barHeight) / 2, barWidth, barHeight, barWidth / 2);
    ctx.fill();
  }

  if (progress >= 0) {
    ctx.fillStyle = "#e9fcff";
    ctx.fillRect(Math.min(width - 1, progress * width), 0, 1, height);
  }
}


function updatePlaybackControls() {
  const playing = !!preview;
  const selectedRow = custom ? null : list.querySelector<HTMLButtonElement>(`[data-name="${current.name}"]`);
  selectedRow?.classList.toggle("is-playing", playing);
  const icon = playing ? "#icon-stop" : "#icon-play";
  selectedRow?.querySelector("use")?.setAttribute("href", icon);
  $("use", playButton).setAttribute("href", icon);
  $("span", playButton).textContent = playing ? "停止" : "试听";
  if (playing) playButton.setAttribute("aria-label", `停止试听：${currentTitle()}`);
  else playButton.removeAttribute("aria-label");
}

function clearPlayback() {
  if (!preview) return;
  const { node } = preview;
  preview = undefined;
  node.onended = null;
  node.stop();
  node.disconnect();
  cancelAnimationFrame(playbackFrame);
  updatePlaybackControls();
  drawWave();
}

function tickPlayback() {
  if (!preview) return;
  const { node, start } = preview;
  const duration = node.buffer!.duration;
  const elapsed = Math.max(0, node.context.currentTime - start);
  drawWave(node.loop ? (elapsed % duration) / duration : Math.min(1, elapsed / duration));
  playbackFrame = requestAnimationFrame(tickPlayback);
}

async function playCurrent() {
  const request = ++playRequest;
  try {
    const ctx = context();
    if (ctx.state !== "running") await ctx.resume();
    if (request !== playRequest) return;
    const data = currentRender();
    if (!data.audio) {
      data.audio = ctx.createBuffer(1, data.samples.length, sampleRate);
      data.audio.getChannelData(0).set(data.samples);
    }
    clearPlayback();
    const node = ctx.createBufferSource();
    node.buffer = data.audio;
    node.loop = !!editedSound.loop;
    node.connect(ctx.destination);
    node.onended = () => {
      if (preview?.node !== node) return;
      preview = undefined;
      node.disconnect();
      cancelAnimationFrame(playbackFrame);
      updatePlaybackControls();
      drawWave();
    };
    node.start();
    preview = { node, start: ctx.currentTime };
    updatePlaybackControls();
    tickPlayback();
  } catch (error) {
    console.error("试听失败", error);
    live.textContent = "试听失败，请重试";
  }
}

function stopPreview() {
  clearTimeout(knobTimer);
  ++playRequest;
  clearPlayback();
}

function togglePreview() {
  if (preview) stopPreview();
  else void playCurrent();
}

function select(item: Item) {
  if (item === current && !custom) return;
  stopPreview();
  custom = undefined;
  exportError.hidden = true;
  current = item;
  knobs = { ...NEUTRAL };
  seed = 0;
  updateSelectedRow();
  renderEditor();
}

function chooseVariant(variant: number) {
  clearTimeout(knobTimer);
  seed = variant;
  renderEditor();
  void playCurrent();
}

function rollVariant() {
  const next = 4 + Math.floor(Math.random() * 9996);
  chooseVariant(next === seed ? 4 + (next - 3) % 9996 : next);
}

async function exportSound(format: "wav" | "ogg") {
  const button = exportButtons[format === "ogg" ? 0 : 1];
  if (button.disabled) return;
  const label = $("span", button);
  const title = label.textContent!;
  const variation = seed > 3 ? "-随机变体" : seed > 0 ? `-变体${seed + 1}` : "";
  const fileTitle = currentTitle().replace(/[<>:"/\\|?*]/g, " ").trim() || "音效";
  const filename = `${fileTitle}${variation}${isNeutral(knobs) ? "" : "-已调音"}.${format}`;
  exportError.hidden = true;
  button.disabled = true;
  button.setAttribute("aria-busy", "true");
  label.textContent = "正在导出";

  try {
    const samples = currentRender().samples;
    let blob: Blob;
    if (format === "wav") {
      blob = new Blob([Uint8Array.from(wav(samples, sampleRate))], { type: "audio/wav" });
    } else {
      const { default: createEncoder } = await import("@audio/encode-ogg");
      const encoder = await createEncoder({ sampleRate, channels: 1, quality: 6 });
      try {
        const pages = Uint8Array.from(encoder.encode([samples]));
        const tail = Uint8Array.from(encoder.flush());
        blob = new Blob([pages, tail], { type: "audio/ogg" });
      } finally {
        encoder.free();
      }
    }
    const url = URL.createObjectURL(blob);
    const link = document.createElement("a");
    link.href = url;
    link.download = filename;
    document.body.append(link);
    link.click();
    link.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
    live.textContent = `已导出 ${filename}`;
  } catch (error) {
    console.error("导出失败", error);
    exportError.textContent = `${format.toUpperCase()} 导出失败，请重试。`;
    exportError.hidden = false;
  } finally {
    label.textContent = title;
    button.disabled = false;
    button.removeAttribute("aria-busy");
  }
}

const categoryNav = $(".categories");
categoryNav.addEventListener("click", (event) => {
  const button = (event.target as HTMLElement).closest<HTMLButtonElement>("[data-category]");
  if (!button) return;
  category = button.dataset.category as Category;
  const fromMenu = categoryMenu.contains(button);
  categoryMenu.open = false;
  renderCategories();
  renderList();
  if (fromMenu) $("summary", categoryMenu).focus();
});

document.addEventListener("click", (event) => {
  if (categoryMenu.open && !categoryMenu.contains(event.target as Node)) categoryMenu.open = false;
});
search.addEventListener("input", renderList);

list.addEventListener("click", (event) => {
  const row = (event.target as HTMLElement).closest<HTMLButtonElement>(".sound-row");
  if (!row) return;
  select(byName.get(row.dataset.name!)!);
  togglePreview();
});

list.addEventListener("keydown", (event) => {
  const row = (event.target as HTMLElement).closest<HTMLButtonElement>(".sound-row");
  if (!row) return;
  const rows = Array.from(list.querySelectorAll<HTMLButtonElement>(".sound-row"));
  const index = rows.indexOf(row);
  const step = { ArrowDown: index + 1, ArrowRight: index + 1, ArrowUp: index - 1, ArrowLeft: index - 1, Home: 0, End: rows.length - 1 }[event.key];
  if (step === undefined) return;
  event.preventDefault();
  const next = rows[Math.max(0, Math.min(rows.length - 1, step))];
  next.focus();
  const item = byName.get(next.dataset.name!)!;
  select(item);
  if (!item.loop) void playCurrent();
});

for (const input of sliders) {
  input.addEventListener("input", () => {
    knobs = { ...knobs, [input.name]: Number(input.value) };
    renderEditor();
    clearTimeout(knobTimer);
    knobTimer = window.setTimeout(() => void playCurrent(), 140);
  });
}
for (const button of takeButtons) button.addEventListener("click", () => chooseVariant(Number(button.dataset.take)));
playButton.addEventListener("click", togglePreview);
rollButton.addEventListener("click", rollVariant);
resetButton.addEventListener("click", () => {
  clearTimeout(knobTimer);
  knobs = { ...NEUTRAL };
  renderEditor();
  void playCurrent();
});
exportButtons[0].addEventListener("click", () => void exportSound("ogg"));
exportButtons[1].addEventListener("click", () => void exportSound("wav"));

window.addEventListener("keydown", (event) => {
  const target = event.target as HTMLElement;
  if (event.key === "Escape" && categoryMenu.open) {
    categoryMenu.open = false;
    $("summary", categoryMenu).focus();
    return;
  }
  if (target === search && event.key === "Escape") {
    search.value = "";
    renderList();
    search.blur();
    return;
  }
  if (event.repeat || event.metaKey || event.ctrlKey || event.altKey || target.matches("input, textarea, [contenteditable]")) return;
  if (event.key === "/") {
    event.preventDefault();
    search.focus();
  } else if (event.key === "p") togglePreview();
  else if (event.key === "r") rollVariant();
  else if (event.key === "d") void exportSound("wav");
  else if (/^[1-4]$/.test(event.key)) chooseVariant(Number(event.key) - 1);
});

function invalidLink() {
  exportError.textContent = "无法打开这个音效链接，请检查配方或重新生成链接。";
  exportError.hidden = false;
}

window.addEventListener("hashchange", () => {
  const hash = readHash();
  if (hash.invalid) return invalidLink();
  if (!hash.item && !hash.custom) return;
  stopPreview();
  exportError.hidden = true;
  custom = hash.custom;
  if (hash.item) {
    current = hash.item;
    if (category !== "all") category = current.cat as Category;
  }
  knobs = hash.knobs;
  seed = hash.seed;
  renderCategories();
  renderList();
  renderEditor();
});

new ResizeObserver(() => drawWave()).observe(waveCanvas);
renderCategories();
renderList();
renderEditor();
if (initial.invalid) invalidLink();

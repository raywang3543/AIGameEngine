/** What the CLI and the MCP server share: loading and validating sounds, the catalogue, reading WAV files. Errors are thrown as plain messages. */
import { existsSync, readFileSync } from "node:fs";
import { basename } from "node:path";
import { get, names } from "./index.ts";
import { render } from "./core/synth.ts";
import type { Sound } from "./core/types.ts";
import * as all from "./sounds.gen.ts";
import { MAX_SAMPLES, RATES, seconds, unwrap } from "./recipe.ts";

export { MAX_SAMPLES, RATES, seconds, unwrap, WAVES } from "./recipe.ts";

export interface Entry {
  name: string;
  cat: string;
  desc: string;
  duration?: number;
  lufs?: number;
}
export interface Catalog {
  categories: Record<string, { title: string; target: number }>;
  sounds: Entry[];
}

let cached: Catalog | undefined;
/** The catalogue: library/catalog.gen.json in the repo, dist/catalog.json in the package. */
export function catalog(): Catalog {
  if (cached) return cached;
  for (const p of ["../library/catalog.gen.json", "./catalog.json"])
    try {
      const j = JSON.parse(readFileSync(new URL(p, import.meta.url), "utf8"));
      return (cached = {
        categories: j.categories,
        sounds: j.sounds.map((s: any) => ({ name: s.name, cat: s.cat, desc: s.desc, duration: s.duration ?? s.m?.duration, lufs: s.lufs ?? s.m?.lufsMax })),
      });
    } catch {}
  return (cached = { categories: {}, sounds: names.map((name) => ({ name, cat: "", desc: "" })) });
}

/** The library sound object for a catalogue name. */
export const soundOf = (name: string) => (all as Record<string, Sound>)[name.replace(/-(\w)/g, (_, c) => c.toUpperCase())];

const parse = (text: string, where: string) => {
  try {
    return JSON.parse(text);
  } catch (e: any) {
    throw new Error(`${where} is not valid JSON: ${e.message}`);
  }
};

/** render() with the sample rate and length checked first, so no request can allocate without bound. */
export function renderChecked(sound: Sound, sampleRate: number, seed = 0): Float32Array {
  if (!Number.isInteger(sampleRate) || sampleRate < RATES[0] || sampleRate > RATES[1]) throw new Error(`the sample rate must be a whole number from ${RATES[0]} to ${RATES[1]} Hz`);
  const n = Math.ceil(seconds(sound) * sampleRate) + 1;
  if (!(n <= MAX_SAMPLES)) throw new Error(`the sound would take ${n} samples; the limit is ${MAX_SAMPLES}`);
  return render(sound, { sampleRate, seed });
}

/** A sound from a catalogue name, a .json file, inline JSON text or an already parsed object. */
export function load(arg: unknown): { sound: Sound; label: string; name?: string } {
  if (arg && typeof arg == "object") return { sound: unwrap(arg), label: "inline" };
  if (typeof arg != "string" || !arg.trim()) throw new Error("missing sound (a name like 'coin', a .json file or inline JSON)");
  if (arg.trim().startsWith("{")) return { sound: unwrap(parse(arg, "the inline sound")), label: "inline" };
  if (arg.endsWith(".json")) {
    if (!existsSync(arg)) throw new Error(`no such file: ${arg}`);
    return { sound: unwrap(parse(readFileSync(arg, "utf8"), arg)), label: basename(arg, ".json") };
  }
  try {
    return { sound: get(arg), label: arg, name: arg };
  } catch (e: any) {
    throw new Error(`${String(e.message).replace(/^plinkfx: /, "")}${/Did you mean/.test(e.message) ? "" : ". Run 'plinkfx list'."}`);
  }
}

/** Minimal WAV reader: 16/24/32-bit PCM or 32-bit float, mixed to mono. */
export function readWav(file: string): { x: Float32Array; sr: number } {
  if (!existsSync(file)) throw new Error(`no such file: ${file}`);
  const b = readFileSync(file),
    v = new DataView(b.buffer, b.byteOffset, b.byteLength);
  if (b.length < 12 || b.toString("ascii", 0, 4) != "RIFF") throw new Error(`${file} is not a WAV file`);
  let o = 12,
    fmt = 1,
    ch = 1,
    sr = 44100,
    bits = 16;
  while (o < b.length - 8) {
    const id = b.toString("ascii", o, o + 4),
      size = v.getUint32(o + 4, true);
    if (id == "fmt ") {
      fmt = v.getUint16(o + 8, true);
      ch = v.getUint16(o + 10, true);
      sr = v.getUint32(o + 12, true);
      bits = v.getUint16(o + 22, true);
      if (fmt == 0xfffe) fmt = v.getUint16(o + 32, true);
    } else if (id == "data") {
      if (![16, 24, 32].includes(bits) || !ch) throw new Error(`${file}: unsupported WAV format (${bits}-bit)`);
      const bps = bits / 8,
        n = Math.floor(Math.min(size, b.length - o - 8) / bps / ch),
        x = new Float32Array(n);
      for (let i = 0; i < n; i++) {
        let s = 0;
        for (let c = 0; c < ch; c++) {
          const p = o + 8 + (i * ch + c) * bps;
          s +=
            fmt == 3 ? v.getFloat32(p, true) : bits == 16 ? v.getInt16(p, true) / 32768 : bits == 24 ? (v.getUint8(p) | (v.getUint8(p + 1) << 8) | (v.getInt8(p + 2) << 16)) / 8388608 : v.getInt32(p, true) / 2147483648;
        }
        x[i] = s / ch;
      }
      return { x, sr };
    }
    o += 8 + size + (size & 1);
  }
  throw new Error(`${file}: no audio data found`);
}

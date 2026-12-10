import type { Sound } from "./core/types.ts";
import { unwrap } from "./recipe.ts";

export const WORKBENCH_SCHEME = "plinkfx-workbench";
export const WORKBENCH_DESKTOP_URL = `${WORKBENCH_SCHEME}://editor/`;
export const WORKBENCH_WEB_URL = "http://127.0.0.1:7003/";
export const WORKBENCH_FRAGMENT_PREFIX = "#sound=";
export const MAX_WORKBENCH_HASH = 24_000;

export interface Knobs {
  pitch: number;
  length: number;
  tone: number;
  space: number;
  crush: number;
}

export const NEUTRAL: Knobs = { pitch: 0, length: 1, tone: 0, space: 0, crush: 16 };

export const KNOB_RANGES = {
  pitch: [-12, 12, 1],
  length: [0.5, 2, 0.05],
  tone: [-1, 1, 0.05],
  space: [0, 0.6, 0.05],
  crush: [3, 16, 1],
} as const satisfies Record<keyof Knobs, readonly [number, number, number]>;

export interface WorkbenchSound {
  sound: string | Sound;
  title?: string;
  knobs: Knobs;
  variant: number;
}

function object(value: unknown): Record<string, unknown> | undefined {
  return value && typeof value === "object" && !Array.isArray(value) ? value as Record<string, unknown> : undefined;
}

export function normalizeWorkbenchSound(input: unknown): WorkbenchSound {
  const data = object(input);
  if (!data) throw new Error("Expected a workbench sound.");

  let sound: string | Sound;
  if (typeof data.sound === "string" && /^[a-z][a-z0-9-]{0,63}$/.test(data.sound)) {
    sound = data.sound;
  } else if (object(data.sound)) {
    sound = unwrap(data.sound);
    if ((sound.echo && sound.echo.length !== 3) || (sound.verb && sound.verb.length !== 2)) {
      throw new Error("Echo needs three numbers and reverb needs two.");
    }
    if (sound.loop !== undefined && typeof sound.loop !== "boolean") throw new Error("Loop must be true or false.");
  } else {
    throw new Error("Sound must be a catalogue ID or a sound recipe.");
  }

  let title: string | undefined;
  if (data.title !== undefined) {
    if (typeof data.title !== "string" || !data.title.trim() || data.title.trim().length > 80 || /[\u0000-\u001f\u007f]/.test(data.title)) {
      throw new Error("Title must be one line of up to 80 characters.");
    }
    title = data.title.trim();
  }

  const knobs = { ...NEUTRAL };
  if (data.knobs !== undefined) {
    const inputKnobs = object(data.knobs);
    if (!inputKnobs) throw new Error("Knobs must be an object.");
    for (const [key, value] of Object.entries(inputKnobs)) {
      if (!Object.hasOwn(KNOB_RANGES, key)) throw new Error(`Unknown knob: ${key}`);
      const name = key as keyof Knobs;
      const [min, max, step] = KNOB_RANGES[name];
      if (typeof value !== "number" || !Number.isFinite(value) || value < min || value > max) {
        throw new Error(`${key} must be from ${min} to ${max}.`);
      }
      knobs[name] = Number((min + Math.round((value - min) / step) * step).toFixed(2));
    }
  }

  const variant = data.variant ?? 0;
  if (typeof variant !== "number" || !Number.isInteger(variant) || variant < 0 || variant > 9999) {
    throw new Error("Variant must be an integer between 0 and 9999.");
  }

  return { sound, title, knobs, variant };
}

export function encodeWorkbenchHash(input: unknown): string {
  const value = normalizeWorkbenchSound(input);
  const bytes = new TextEncoder().encode(JSON.stringify({ version: 1, ...value }));
  if (bytes.length * 4 / 3 + WORKBENCH_FRAGMENT_PREFIX.length > MAX_WORKBENCH_HASH) {
    throw new Error("The sound recipe is too large for a workbench link.");
  }
  const payload = btoa(Array.from(bytes, (byte) => String.fromCharCode(byte)).join(""))
    .replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
  return WORKBENCH_FRAGMENT_PREFIX + payload;
}

export function decodeWorkbenchHash(hash: string): WorkbenchSound {
  if (!hash.startsWith(WORKBENCH_FRAGMENT_PREFIX) || hash.length > MAX_WORKBENCH_HASH) {
    throw new Error("Invalid workbench link.");
  }
  const payload = hash.slice(WORKBENCH_FRAGMENT_PREFIX.length);
  if (!/^[A-Za-z0-9_-]+$/.test(payload)) throw new Error("Invalid workbench payload.");
  const bytes = Uint8Array.from(atob(payload.replaceAll("-", "+").replaceAll("_", "/")), (char) => char.charCodeAt(0));
  const data = object(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)));
  if (data?.version !== 1) throw new Error("Unsupported workbench link version.");
  return normalizeWorkbenchSound(data);
}

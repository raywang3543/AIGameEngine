import * as Tone from 'tone'
import midiPkg from '@tonejs/midi'
import type { Midi as MidiType } from '@tonejs/midi'
const { Midi } = midiPkg
import {
  parseAuto,
  parseAbc,
  validate,
  getAllNotes,
  getMeasureCount,
  getPartCount,
  type Score,
} from 'musicxml-io'
import { exportMidiWithTimingMap } from 'musicxml-io/midi'
import type { TimingSidecar } from 'musicxml-io'

// ---- DOM helpers ----
function el<T extends Element>(id: string): T {
  const node = document.getElementById(id)
  if (!node) throw new Error(`Missing element #${id}`)
  return node as unknown as T
}

const infoCard = el<HTMLElement>('infoCard')
const playerCard = el<HTMLElement>('playerCard')
const dropzone = el<HTMLElement>('dropzone')
const fileInput = el<HTMLInputElement>('fileInput')
const errorMsg = el<HTMLElement>('errorMsg')
const validationMsg = el<HTMLElement>('validationMsg')
const changeBtn = el<HTMLButtonElement>('changeBtn')

const infoTitle = el<HTMLElement>('infoTitle')
const infoParts = el<HTMLElement>('infoParts')
const infoMeasures = el<HTMLElement>('infoMeasures')
const infoNotes = el<HTMLElement>('infoNotes')
const infoDuration = el<HTMLElement>('infoDuration')
const infoFormat = el<HTMLElement>('infoFormat')

const baseCanvas = el<HTMLCanvasElement>('rollBase')
const playCanvas = el<HTMLCanvasElement>('rollPlay')
const rollEmpty = el<HTMLElement>('rollEmpty')
const playBtn = el<HTMLButtonElement>('playBtn')
const playIcon = el<SVGElement>('playIcon')
const stopBtn = el<HTMLButtonElement>('stopBtn')
const seekEl = el<HTMLInputElement>('seek')
const timeNow = el<HTMLElement>('timeNow')
const timeTotal = el<HTMLElement>('timeTotal')
const rateSelect = el<HTMLSelectElement>('rateSelect')
const timbreSelect = el<HTMLSelectElement>('timbreSelect')
const volumeEl = el<HTMLInputElement>('volume')
const exportMeta = el<HTMLElement>('exportMeta')
const downloadBtn = el<HTMLButtonElement>('downloadBtn')

// ---- State ----
let score: Score | null = null
let midiBytes: Uint8Array | null = null
let sidecar: TimingSidecar | null = null
let midi: MidiType | null = null
let sourceName = ''
let durationSec = 0
// 校验存在 error 时为 true：仍可试听，但禁止下载，避免导出与原谱不一致的 MIDI
let exportBlocked = false

let synth: Tone.PolySynth<Tone.Synth> | null = null
let drum: Tone.MembraneSynth | null = null
let scheduled = false
let rate = 1
let rafId = 0
let playing = false
let seeking = false

const PLAY_PATH = 'M8 5v14l11-7z'
const PAUSE_PATH = 'M6 5h4v14H6zM14 5h4v14h-4z'

function fmtTime(sec: number): string {
  if (!isFinite(sec) || sec < 0) sec = 0
  const m = Math.floor(sec / 60)
  const s = Math.floor(sec % 60)
  return `${m}:${s.toString().padStart(2, '0')}`
}

function safeTitle(s: Score): string {
  const m = s.metadata
  return m.workTitle || m.movementTitle || '未命名乐谱'
}

function showError(message: string) {
  errorMsg.textContent = message
  errorMsg.hidden = false
}

function clearError() {
  errorMsg.textContent = ''
  errorMsg.hidden = true
}

// ---- File loading ----
// 格式按文件内容判断，不依赖扩展名：拖拽或改名不会走错解析器。
const ZIP_MAGIC = [0x50, 0x4b, 0x03, 0x04]
const MUSICXML_ROOT = /<(?:[A-Za-z0-9_.-]+:)?score-(?:partwise|timewise)\b/
// ABC 记谱以 X: 字段开头（其前可有 BOM、空行与 % 注释）；缺少 X: 时至少要有 K: 调号字段
const ABC_HEADER = /^(?:\uFEFF)?(?:\s*%[^\n]*\n|\s*\n)*\s*X:/
const ABC_FIELD = /(?:^|\n)\s*[XK]:\s*\S/

function isZip(buf: Uint8Array): boolean {
  return ZIP_MAGIC.every((byte, i) => buf[i] === byte)
}

function looksLikeAbc(text: string): boolean {
  return ABC_HEADER.test(text) || ABC_FIELD.test(text)
}

async function parseFile(file: File): Promise<{ score: Score; format: string }> {
  const buf = new Uint8Array(await file.arrayBuffer())
  // .mxl 是 ZIP 容器，用魔数判断
  if (isZip(buf)) return { score: parseAuto(buf), format: 'MusicXML (.mxl 压缩)' }
  const text = new TextDecoder('utf-8').decode(buf)
  if (MUSICXML_ROOT.test(text)) return { score: parseAuto(text), format: 'MusicXML (.xml)' }
  if (looksLikeAbc(text)) return { score: parseAbc(text), format: 'ABC notation' }
  // 两者都不像：交给 parseAuto 抛出明确的错误，避免把普通文本当成空乐谱
  return { score: parseAuto(text), format: 'MusicXML (.xml)' }
}

async function loadFile(file: File) {
  clearError()
  stopPlayback()
  resetRoll()

  try {
    if (file.size > 25 * 1024 * 1024) throw new Error('文件超过 25 MB，请换一个更小的乐谱。')

    const parsed = await parseFile(file)
    score = parsed.score
    sourceName = file.name

    const result = validate(score)
    const notes = getAllNotes(score).length
    const measures = getMeasureCount(score)
    const parts = getPartCount(score)
    const hasErrors = result.errors.length > 0
    // 没有任何音符的“乐谱”多半是把普通文本当成了 ABC，导出只会得到空 MIDI
    const isEmpty = notes === 0
    exportBlocked = hasErrors || isEmpty

    infoTitle.textContent = safeTitle(score)
    infoParts.textContent = `${parts} 个`
    infoMeasures.textContent = `${measures} 小节`
    infoNotes.textContent = `${notes} 个`
    infoDuration.textContent = '计算中…'
    infoFormat.textContent = parsed.format

    if (hasErrors) {
      validationMsg.textContent = `校验发现 ${result.errors.length} 处错误，已停止导出：${result.errors[0].message}${result.errors.length > 1 ? ' …' : ''}`
      validationMsg.className = 'validation err'
      validationMsg.hidden = false
    } else if (isEmpty) {
      validationMsg.textContent = '乐谱中没有任何音符，已停止导出。请确认文件是有效的 MusicXML 或 ABC 乐谱。'
      validationMsg.className = 'validation err'
      validationMsg.hidden = false
    } else if (result.warnings.length > 0) {
      validationMsg.textContent = `可正常转换，但有 ${result.warnings.length} 条提示：${result.warnings[0].message}${result.warnings.length > 1 ? ' …' : ''}`
      validationMsg.className = 'validation warn'
      validationMsg.hidden = false
    } else {
      validationMsg.textContent = '乐谱结构校验通过。'
      validationMsg.className = 'validation ok'
      validationMsg.hidden = false
    }

    const exported = exportMidiWithTimingMap(score, { defaultTempo: 120 })
    midiBytes = exported.midi
    sidecar = exported.sidecar
    durationSec = sidecar.durationSec

    midi = new Midi(midiBytes)
    // @tonejs/midi parses seconds using its own tempo map; keep our sidecar as
    // the authoritative duration so the UI matches the exported file.
    durationSec = Math.max(durationSec, midi.duration)

    infoDuration.textContent = fmtTime(durationSec)
    timeTotal.textContent = fmtTime(durationSec)
    exportMeta.textContent = exportBlocked
      ? `${safeTitle(score)} · ${hasErrors ? '校验未通过，已停止导出' : '没有可导出的音符'}`
      : `${safeTitle(score)} · ${(midiBytes.byteLength / 1024).toFixed(1)} KB · ${midi.tracks.length} 条音轨`

    downloadBtn.disabled = exportBlocked
    infoCard.hidden = false
    playerCard.hidden = false

    buildSchedule()
    drawRoll()
  } catch (err) {
    score = null
    midiBytes = null
    sidecar = null
    midi = null
    exportBlocked = true
    downloadBtn.disabled = true
    infoCard.hidden = true
    playerCard.hidden = true
    showError(`解析失败：${err instanceof Error ? err.message : String(err)}。请确认文件是有效的 MusicXML 或 ABC 乐谱。`)
  }
}

// ---- Playback ----
function ensureSynths() {
  if (synth) return
  const type = timbreSelect.value as 'sine' | 'triangle' | 'square' | 'sawtooth'
  synth = new Tone.PolySynth({
    voice: Tone.Synth,
    maxPolyphony: 64,
    options: {
      oscillator: { type },
      envelope: { attack: 0.01, decay: 0.2, sustain: 0.3, release: 0.9 },
    },
  }).toDestination()
  drum = new Tone.MembraneSynth().toDestination()
  synth.volume.value = -8
  drum.volume.value = -6
}

// transport.seconds is real audio time (independent of bpm), so tempo scaling
// is done by dividing each note's score-time position by `rate` at schedule time.
function buildSchedule() {
  if (!midi) return
  const transport = Tone.getTransport()
  transport.cancel(0)
  transport.seconds = 0

  for (const track of midi.tracks) {
    const isDrum = track.instrument.percussion
    for (const note of track.notes) {
      transport.scheduleOnce((time) => {
        if (isDrum) {
          drum?.triggerAttackRelease(note.name, Math.min(note.duration, 0.3) / rate, time, Math.max(0.05, note.velocity))
        } else {
          synth?.triggerAttackRelease(note.name, Math.max(0.02, note.duration) / rate, time, Math.max(0.05, note.velocity))
        }
      }, note.time / rate)
    }
  }
  scheduled = true
}

// Convert real transport seconds to musical/score seconds.
function scoreSeconds(): number {
  return Tone.getTransport().seconds * rate
}

function setPlayIcon(isPlaying: boolean) {
  playIcon.innerHTML = `<path d="${isPlaying ? PAUSE_PATH : PLAY_PATH}" />`
  playBtn.setAttribute('aria-label', isPlaying ? '暂停' : '播放')
}

async function togglePlay() {
  if (!midi) return
  await Tone.start()
  ensureSynths()

  const transport = Tone.getTransport()
  if (playing) {
    transport.pause()
    playing = false
    setPlayIcon(false)
    return
  }

  if (!scheduled) buildSchedule()
  transport.start()
  playing = true
  setPlayIcon(true)
  startTicker()
}

function stopPlayback() {
  const transport = Tone.getTransport()
  transport.stop()
  transport.cancel(0)
  scheduled = false
  playing = false
  setPlayIcon(false)
  if (rafId) cancelAnimationFrame(rafId)
  rafId = 0
  timeNow.textContent = '0:00'
  seekEl.value = '0'
  drawPlayhead(0)
}

function startTicker() {
  if (rafId) cancelAnimationFrame(rafId)
  const tick = () => {
    if (playing) {
      const sec = Math.min(scoreSeconds(), durationSec)
      if (scoreSeconds() >= durationSec) {
        stopPlayback()
        return
      }
      if (!seeking) {
        timeNow.textContent = fmtTime(sec)
        seekEl.value = String(Math.min(1000, Math.round((sec / Math.max(0.001, durationSec)) * 1000)))
        drawPlayhead(sec)
      }
    }
    rafId = requestAnimationFrame(tick)
  }
  rafId = requestAnimationFrame(tick)
}

// ---- Piano roll ----
function sizeCanvas(canvas: HTMLCanvasElement): CanvasRenderingContext2D {
  const dpr = window.devicePixelRatio || 1
  const rect = canvas.getBoundingClientRect()
  canvas.width = Math.max(1, Math.round(rect.width * dpr))
  canvas.height = Math.max(1, Math.round(rect.height * dpr))
  const ctx = canvas.getContext('2d')!
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
  return ctx
}

// 卷帘音域按乐谱实际音高自适应：两侧各留 2 个半音，跨度至少 24 个半音，限制在 0–127
const PITCH_MIN = 0
const PITCH_MAX = 127
const PITCH_PAD = 2
const MIN_PITCH_SPAN = 24
const FALLBACK_RANGE = { lo: 21, hi: 108 }

function computePitchRange(): { lo: number; hi: number } {
  let lo = Infinity
  let hi = -Infinity
  for (const track of midi?.tracks ?? []) {
    for (const note of track.notes) {
      if (note.midi < lo) lo = note.midi
      if (note.midi > hi) hi = note.midi
    }
  }
  if (!isFinite(lo) || !isFinite(hi)) return FALLBACK_RANGE

  lo = Math.max(PITCH_MIN, lo - PITCH_PAD)
  hi = Math.min(PITCH_MAX, hi + PITCH_PAD)
  const missing = MIN_PITCH_SPAN - (hi - lo + 1)
  if (missing > 0) {
    hi = Math.min(PITCH_MAX, hi + Math.ceil(missing / 2))
    lo = Math.max(PITCH_MIN, lo - Math.floor(missing / 2))
    // 触到 0 或 127 后从另一侧补足
    if (hi - lo + 1 < MIN_PITCH_SPAN) {
      if (hi === PITCH_MAX) lo = Math.max(PITCH_MIN, hi - MIN_PITCH_SPAN + 1)
      else hi = Math.min(PITCH_MAX, lo + MIN_PITCH_SPAN - 1)
    }
  }
  return { lo, hi }
}

function drawRoll() {
  if (!midi || !midi.tracks.some((t) => t.notes.length > 0)) {
    rollEmpty.hidden = false
    return
  }
  rollEmpty.hidden = true
  const ctx = sizeCanvas(baseCanvas)
  const w = baseCanvas.getBoundingClientRect().width
  const h = baseCanvas.getBoundingClientRect().height
  ctx.clearRect(0, 0, w, h)

  const { lo: pitchLo, hi: pitchHi } = computePitchRange()
  const pitchSpan = pitchHi - pitchLo + 1

  // Horizontal guides on every C
  ctx.strokeStyle = 'rgba(152, 164, 182, 0.10)'
  ctx.lineWidth = 1
  for (let p = Math.ceil(pitchLo / 12) * 12; p <= pitchHi; p += 12) {
    const y = h - ((p - pitchLo) / pitchSpan) * h
    ctx.beginPath()
    ctx.moveTo(0, y)
    ctx.lineTo(w, y)
    ctx.stroke()
  }
  // Vertical time guides
  const bars = 8
  for (let i = 1; i < bars; i++) {
    const x = (i / bars) * w
    ctx.beginPath()
    ctx.moveTo(x, 0)
    ctx.lineTo(x, h)
    ctx.stroke()
  }

  const accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#5b8cff'
  ctx.fillStyle = accent
  for (const track of midi.tracks) {
    for (const note of track.notes) {
      const x = (note.time / Math.max(0.001, durationSec)) * w
      const nw = Math.max(1.2, (note.duration / Math.max(0.001, durationSec)) * w)
      const y = h - ((note.midi - pitchLo) / pitchSpan) * h
      const nh = Math.max(1.5, h / pitchSpan - 0.4)
      ctx.globalAlpha = track.instrument.percussion ? 0.55 : 0.75
      ctx.fillRect(x, y - nh, nw, nh)
    }
  }
  ctx.globalAlpha = 1
  drawPlayhead(scoreSeconds())
}

function drawPlayhead(sec: number) {
  const ctx = sizeCanvas(playCanvas)
  const w = playCanvas.getBoundingClientRect().width
  const h = playCanvas.getBoundingClientRect().height
  ctx.clearRect(0, 0, w, h)
  if (!midi) return
  const x = (sec / Math.max(0.001, durationSec)) * w
  const accent = getComputedStyle(document.documentElement).getPropertyValue('--accent').trim() || '#5b8cff'
  ctx.strokeStyle = accent
  ctx.lineWidth = 2
  ctx.beginPath()
  ctx.moveTo(x, 0)
  ctx.lineTo(x, h)
  ctx.stroke()
}

function resetRoll() {
  midi = null
  durationSec = 0
  rollEmpty.hidden = false
  const ctx = baseCanvas.getContext('2d')
  if (ctx) ctx.clearRect(0, 0, baseCanvas.width, baseCanvas.height)
  drawPlayhead(0)
}

// ---- Events ----
dropzone.addEventListener('click', () => fileInput.click())
dropzone.addEventListener('keydown', (e) => {
  if (e.key === 'Enter' || e.key === ' ') {
    e.preventDefault()
    fileInput.click()
  }
})
changeBtn.addEventListener('click', () => fileInput.click())

fileInput.addEventListener('change', () => {
  const file = fileInput.files?.[0]
  if (file) void loadFile(file)
  fileInput.value = ''
})

for (const event of ['dragenter', 'dragover']) {
  dropzone.addEventListener(event, (e) => {
    e.preventDefault()
    dropzone.classList.add('dragover')
  })
}
for (const event of ['dragleave', 'drop']) {
  dropzone.addEventListener(event, (e) => {
    e.preventDefault()
    dropzone.classList.remove('dragover')
  })
}
dropzone.addEventListener('drop', (e) => {
  const file = e.dataTransfer?.files?.[0]
  if (file) void loadFile(file)
})

playBtn.addEventListener('click', () => void togglePlay())
stopBtn.addEventListener('click', stopPlayback)

seekEl.addEventListener('pointerdown', () => { seeking = true })
seekEl.addEventListener('pointerup', () => {
  seeking = false
  if (!midi) return
  const scoreSec = (Number(seekEl.value) / 1000) * durationSec
  Tone.getTransport().seconds = scoreSec / rate
  timeNow.textContent = fmtTime(scoreSec)
  drawPlayhead(scoreSec)
})

rateSelect.addEventListener('change', () => {
  rate = Number(rateSelect.value) || 1
  if (!midi) return
  const wasPlaying = playing
  const scoreSec = scoreSeconds()
  stopPlayback()
  buildSchedule()
  Tone.getTransport().seconds = scoreSec / rate
  timeNow.textContent = fmtTime(Math.min(scoreSec, durationSec))
  drawPlayhead(Math.min(scoreSec, durationSec))
  if (wasPlaying) {
    void Tone.start().then(() => {
      Tone.getTransport().start()
      playing = true
      setPlayIcon(true)
      startTicker()
    })
  }
})

timbreSelect.addEventListener('change', () => {
  if (!synth) return
  synth.set({ oscillator: { type: timbreSelect.value as 'sine' | 'triangle' | 'square' | 'sawtooth' } })
})

volumeEl.addEventListener('input', () => {
  const v = Number(volumeEl.value)
  Tone.getDestination().volume.value = v === 0 ? -Infinity : 20 * Math.log10(v / 100)
})

downloadBtn.addEventListener('click', () => {
  if (!midiBytes || exportBlocked) return
  const blob = new Blob([midiBytes as BlobPart], { type: 'audio/midi' })
  const url = URL.createObjectURL(blob)
  const a = document.createElement('a')
  const base = sourceName.replace(/\.[^.]+$/, '')
  a.href = url
  a.download = `${base || safeTitle(score!) || 'score'}.mid`
  document.body.appendChild(a)
  a.click()
  a.remove()
  setTimeout(() => URL.revokeObjectURL(url), 1000)
})

window.addEventListener('resize', () => {
  if (midi) drawRoll()
})

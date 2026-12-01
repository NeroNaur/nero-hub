// Tiny answer sounds made with the Web Audio API (no audio files).
import { ref, watch } from 'vue'

const KEY = 'nero-hub:sound'
let saved = null
try { saved = localStorage.getItem(KEY) } catch {}
export const soundOn = ref(saved !== 'off') // on by default
watch(soundOn, (v) => {
  try { localStorage.setItem(KEY, v ? 'on' : 'off') } catch {}
})

let ctx
function audio() {
  const AC = window.AudioContext || window.webkitAudioContext
  if (!AC) return null
  ctx ||= new AC()
  if (ctx.state === 'suspended') ctx.resume()
  return ctx
}

function tone(c, freq, start, dur, { type = 'sine', vol = 0.18, slideTo } = {}) {
  const o = c.createOscillator()
  const g = c.createGain()
  o.type = type
  o.frequency.setValueAtTime(freq, start)
  if (slideTo) o.frequency.exponentialRampToValueAtTime(slideTo, start + dur)
  g.gain.setValueAtTime(0.0001, start)
  g.gain.exponentialRampToValueAtTime(vol, start + 0.012)
  g.gain.exponentialRampToValueAtTime(0.0001, start + dur)
  o.connect(g).connect(c.destination)
  o.start(start)
  o.stop(start + dur + 0.02)
}

export function playResult(correct) {
  if (!soundOn.value) return
  try {
    const c = audio()
    if (!c) return
    const t = c.currentTime + 0.01
    if (correct) {
      tone(c, 880, t, 0.14) // A5
      tone(c, 1318.5, t + 0.09, 0.22) // E6: quick rising "ding"
    } else {
      tone(c, 196, t, 0.28, { type: 'triangle', vol: 0.22, slideTo: 130 }) // soft low "bonk"
    }
  } catch {
    /* audio not available: stay silent */
  }
}

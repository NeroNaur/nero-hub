<script setup>
// Admin: add "Why" explanations to questions that already exist, matched by question text + answer.
import { ref } from 'vue'
import { getSubjectFull, applyWhy, clearCache } from '@/lib/api'

const emit = defineEmits(['done', 'error'])
const text = ref('')
const plan = ref(null) // { subject, updates, unmatched, already, entries }
const err = ref('')
const busy = ref(false)

const norm = (s) => String(s ?? '').trim().replace(/\s+/g, ' ')
const key = (prompt, answer) => norm(prompt) + '\u0000' + JSON.stringify(answer)

async function readFile(e) {
  const f = e.target.files?.[0]
  if (f) text.value = await f.text()
  e.target.value = ''
  await preview()
}

async function preview() {
  err.value = ''
  plan.value = null
  let raw
  try {
    raw = JSON.parse(text.value)
  } catch (e) {
    return (err.value = 'Not valid JSON: ' + e.message)
  }
  const entries = Array.isArray(raw.why) ? raw.why : []
  if (!raw.subject || !entries.length) return (err.value = 'The file needs "subject" and a "why" list.')
  busy.value = true
  try {
    const s = await getSubjectFull(raw.subject, { fresh: true })
    if (!s) throw new Error(`No subject with slug "${raw.subject}".`)
    const byKey = new Map()
    for (const q of s.allQuestions) {
      const k = key(q.prompt, q.answer)
      if (!byKey.has(k)) byKey.set(k, [])
      byKey.get(k).push(q)
    }
    const updates = []
    const unmatched = []
    for (const e of entries) {
      if (!e?.why?.trim()) continue
      const hits = byKey.get(key(e.prompt, e.answer)) || []
      if (!hits.length) unmatched.push(e.prompt)
      for (const q of hits) updates.push({ table: q.quiz_id ? 'quiz_questions' : 'questions', id: q.id, why: e.why.trim(), prompt: q.prompt })
    }
    const covered = new Set(updates.map((u) => u.id))
    const missing = s.allQuestions.filter((q) => !covered.has(q.id) && !q.why).length
    plan.value = { subject: s, updates, unmatched, missing, entries: entries.length }
  } catch (e) {
    err.value = e.message
  } finally {
    busy.value = false
  }
}

async function apply() {
  busy.value = true
  try {
    const n = await applyWhy(plan.value.updates)
    clearCache(plan.value.subject.slug)
    emit('done', `Added "Why" to ${n} questions in ${plan.value.subject.name}`)
    plan.value = null
    text.value = ''
  } catch (e) {
    emit('error', e.message)
  } finally {
    busy.value = false
  }
}
</script>

<template>
  <section class="mt-10 rounded-2xl border border-line bg-panel p-5">
    <h2 class="font-display text-lg font-bold">Add "Why" explanations</h2>
    <p class="mt-1 text-sm text-muted">
      Adds plain-words explanations to questions you already have (lessons and quizzes), matched by question text and answer.
      Nothing is re-imported, so your progress stays.
    </p>
    <div class="mt-3 flex flex-wrap items-center gap-3">
      <label class="cursor-pointer rounded-lg border border-line px-4 py-2 text-sm hover:border-white/40">
        Choose .json file…
        <input type="file" accept=".json,application/json" class="hidden" @change="readFile" />
      </label>
      <span class="text-xs text-muted">or paste it below</span>
    </div>
    <textarea v-model="text" rows="3" placeholder='{ "subject": "blockchain", "why": [ { "prompt": "...", "answer": ..., "why": "..." } ] }' class="mt-3 w-full rounded-lg border border-line bg-ink px-3 py-2 font-mono text-xs" @change="preview" />
    <button v-if="text && !plan" class="mt-2 rounded-lg border border-line px-4 py-1.5 text-sm hover:border-white/40" :disabled="busy" @click="preview">Check file</button>
    <p v-if="err" class="mt-2 text-sm text-red-300">{{ err }}</p>
    <p v-if="busy" class="mt-2 text-sm text-muted">Working…</p>

    <div v-if="plan" class="mt-3 space-y-2 text-sm">
      <p>
        <span class="font-semibold">{{ plan.subject.name }}:</span>
        {{ plan.updates.length }} questions will get a "Why" (from {{ plan.entries }} explanations in the file;
        questions that appear in more than one place get it everywhere).
      </p>
      <p v-if="plan.missing" class="text-muted">{{ plan.missing }} questions in this subject still won't have one.</p>
      <details v-if="plan.unmatched.length" class="text-amber-200">
        <summary class="cursor-pointer">{{ plan.unmatched.length }} explanations didn't match any question (text or answer changed)</summary>
        <ul class="mt-1 list-disc pl-5 text-xs text-muted">
          <li v-for="(u, i) in plan.unmatched" :key="i">{{ u }}</li>
        </ul>
      </details>
      <div class="flex gap-2">
        <button class="rounded-lg bg-accent px-4 py-1.5 font-semibold text-ink disabled:opacity-40" :disabled="busy || !plan.updates.length" @click="apply">
          Add to {{ plan.updates.length }} questions
        </button>
        <button class="rounded-lg border border-line px-4 py-1.5 hover:border-white/40" @click="plan = null">Cancel</button>
      </div>
    </div>
  </section>
</template>

<script setup>
import { ref, reactive, computed, watch } from 'vue'
import { user } from '@/lib/auth'
import { canEdit, editMode } from '@/lib/editMode'
import { listPrompts, savePrompt, deletePrompt, listSubjects } from '@/lib/api'
import { download, stamp } from '@/lib/backup'
import LoadState from '@/components/LoadState.vue'

const mock = import.meta.env.VITE_MOCK === '1'
const signedIn = computed(() => mock || Boolean(user.value))
const editing = computed(() => (mock ? editMode.on : canEdit.value))

const prompts = ref([])
const subjects = ref([])
const loading = ref(true)
const error = ref(null)
const flash = ref('')

async function load() {
  loading.value = true
  error.value = null
  try {
    const [p, s] = await Promise.all([listPrompts(), listSubjects().catch(() => [])])
    prompts.value = p
    subjects.value = s
  } catch (e) {
    error.value = e
  } finally {
    loading.value = false
  }
}
watch(signedIn, (v) => v && load(), { immediate: true })

const subjectById = computed(() => Object.fromEntries(subjects.value.map((s) => [s.id, s])))

// ---------- filters ----------
const search = ref('')
const label = ref('')
const subject = ref('') // '' = all, 'none' = no subject, else id
const labels = computed(() => {
  const n = {}
  for (const p of prompts.value) n[p.label] = (n[p.label] || 0) + 1
  return Object.entries(n).sort((a, b) => a[0].localeCompare(b[0]))
})
const shown = computed(() => {
  const q = search.value.trim().toLowerCase()
  return prompts.value
    .filter((p) => !label.value || p.label === label.value)
    .filter((p) => !subject.value || (subject.value === 'none' ? !p.subject_id : p.subject_id === subject.value))
    .filter((p) => !q || [p.title, p.label, p.note, p.body].some((x) => x?.toLowerCase().includes(q)))
    .sort((a, b) => Number(b.pinned) - Number(a.pinned) || String(b.updated_at).localeCompare(String(a.updated_at)))
})

// ---------- fill-in blanks: any [bracketed text] ----------
// Skips JSON like ["A", "B"] (starts with a quote), empty [] and markdown links [text](url).
const BLANK = /\[([A-Za-z][^[\]"\n]{0,160})\](?!\()/g
const isCaps = (t) => t === t.toUpperCase()
function blanksOf(body) {
  const seen = new Map()
  for (const m of body.matchAll(BLANK)) {
    const key = m[1]
    if (seen.has(key)) continue
    // label: the words just before the blank on the same line ("- Rubric: [paste…]" → "Rubric")
    const before = body.slice(body.lastIndexOf('\n', m.index) + 1, m.index).replace(/^[\s\-*•\d.]+/, '').replace(/[:\s]+$/, '')
    const short = before.length <= 40 ? before : '…' + before.slice(-40).replace(/^\S*\s/, '')
    const label = isCaps(key) ? key.charAt(0) + key.slice(1).toLowerCase() : short || key
    seen.set(key, {
      key,
      label,
      hint: isCaps(key) ? '' : key,
      multi: /^(paste|attach|describe)/i.test(key),
    })
  }
  return [...seen.values()]
}
function segments(body) {
  const out = []
  let last = 0
  for (const m of body.matchAll(BLANK)) {
    if (m.index > last) out.push({ t: body.slice(last, m.index) })
    out.push({ t: m[0], blank: true })
    last = m.index + m[0].length
  }
  if (last < body.length) out.push({ t: body.slice(last) })
  return out
}

const ui = reactive({}) // per prompt id: { open, fill, values, copied, confirmDelete }
const st = (id) => (ui[id] ||= { open: false, fill: false, values: {}, copied: '', confirmDelete: false })

async function copyText(text) {
  try {
    await navigator.clipboard.writeText(text)
  } catch {
    const t = Object.assign(document.createElement('textarea'), { value: text })
    document.body.appendChild(t)
    t.select()
    document.execCommand('copy')
    t.remove()
  }
}
async function copy(p, mode) {
  const s = st(p.id)
  if (!mode && blanksOf(p.body).length) return (s.fill = !s.fill)
  let text = p.body
  if (mode === 'filled') text = p.body.replace(BLANK, (m, key) => s.values[key]?.trim() || m)
  await copyText(text)
  s.copied = mode === 'filled' ? 'Copied with your answers' : 'Copied'
  s.fill = false
  setTimeout(() => (s.copied = ''), 1800)
}

// ---------- add / edit / delete ----------
const draft = ref(null) // the prompt being edited (copy), or a new one
const draftError = ref('')
function startNew() {
  draft.value = { id: null, title: '', label: label.value || '', subject_id: subject.value && subject.value !== 'none' ? subject.value : null, body: '', note: '', pinned: false }
  draftError.value = ''
}
function startEdit(p) {
  draft.value = { ...p, note: p.note || '' }
  draftError.value = ''
}
async function saveDraft() {
  const d = draft.value
  if (!d.title.trim()) return (draftError.value = 'Give it a title.')
  if (!d.body.trim()) return (draftError.value = 'The prompt is empty.')
  try {
    const saved = await savePrompt(d)
    prompts.value = [saved, ...prompts.value.filter((x) => x.id !== saved.id)]
    draft.value = null
    toast('Saved')
  } catch (e) {
    draftError.value = e.message
  }
}
async function togglePin(p) {
  if (!editing.value) return
  try {
    const saved = await savePrompt({ ...p, pinned: !p.pinned })
    Object.assign(p, saved)
  } catch (e) {
    toast(e.message)
  }
}
async function remove(p) {
  try {
    await deletePrompt(p.id)
    prompts.value = prompts.value.filter((x) => x.id !== p.id)
    toast('Deleted')
  } catch (e) {
    toast(e.message)
  }
}
function toast(msg) {
  flash.value = msg
  setTimeout(() => (flash.value = ''), 2200)
}

function backup() {
  download(
    {
      backup_of: 'prompts',
      backup_date: new Date().toISOString(),
      prompts: prompts.value.map((p) => ({ title: p.title, label: p.label, subject: subjectById.value[p.subject_id]?.slug ?? null, pinned: p.pinned, note: p.note ?? null, body: p.body })),
    },
    `nero-hub-prompts-backup-${stamp()}.json`,
  )
}

const fmt = (d) => (d ? new Date(d).toLocaleDateString('en-PH', { month: 'short', day: 'numeric', year: 'numeric' }) : '')
const lines = (b) => b.split('\n').length
const input = 'w-full rounded-lg border border-line bg-ink px-3 py-2 text-sm focus:border-white/40 focus:outline-none'
const chip = (on) => (on ? 'border-accent bg-accent text-ink' : 'border-line text-muted hover:border-white/40 hover:text-white')
</script>

<template>
  <div class="mx-auto max-w-4xl">
    <p class="mb-2 font-mono text-xs text-accent">PROMPTS</p>
    <div class="mb-6 flex flex-wrap items-end gap-3">
      <h1 class="font-display text-3xl font-bold tracking-tight">Your prompts</h1>
      <span class="mb-1 rounded bg-white/5 px-2 py-0.5 font-mono text-xs text-muted">🔒 only you can see these</span>
      <button v-if="signedIn && prompts.length" class="mb-1 ml-auto text-sm text-muted underline hover:text-white" @click="backup">⬇ Backup</button>
    </div>

    <div v-if="!signedIn" class="rounded-xl border border-line bg-panel p-6 text-sm text-muted">
      This page is private. <RouterLink to="/admin" class="font-semibold text-accent underline">Log in</RouterLink> to see your prompts.
    </div>

    <LoadState v-else :loading="loading" :error="error">
      <!-- filters -->
      <div class="mb-5 space-y-3">
        <input v-model="search" type="search" placeholder="Search titles, notes and prompt text…" :class="input" />
        <div class="flex flex-wrap items-center gap-2 text-sm">
          <button class="rounded-full border px-3 py-1" :class="chip(!label)" @click="label = ''">All <span class="font-mono text-xs opacity-70">{{ prompts.length }}</span></button>
          <button v-for="[l, n] in labels" :key="l" class="rounded-full border px-3 py-1" :class="chip(label === l)" @click="label = label === l ? '' : l">
            {{ l }} <span class="font-mono text-xs opacity-70">{{ n }}</span>
          </button>
          <select v-model="subject" class="ml-auto rounded-lg border border-line bg-ink px-2 py-1 text-sm">
            <option value="">All subjects</option>
            <option value="none">No subject</option>
            <option v-for="s in subjects" :key="s.id" :value="s.id">{{ s.name }}</option>
          </select>
        </div>
      </div>

      <!-- editor (new or existing) -->
      <div v-if="draft" class="mb-5 space-y-3 rounded-xl border border-accent/60 bg-panel p-4">
        <p class="font-mono text-xs text-accent">{{ draft.id ? 'EDIT PROMPT' : 'NEW PROMPT' }}</p>
        <label class="block text-xs text-muted">Title<input v-model="draft.title" placeholder="e.g. Lesson JSON (all subjects)" :class="input" class="mt-1" /></label>
        <div class="grid gap-3 sm:grid-cols-2">
          <label class="text-xs text-muted">
            Label
            <input v-model="draft.label" list="prompt-labels" placeholder="e.g. Lesson JSON, Quiz JSON, School work" :class="input" class="mt-1" />
            <datalist id="prompt-labels"><option v-for="[l] in labels" :key="l" :value="l" /></datalist>
          </label>
          <label class="text-xs text-muted">
            Subject (optional)
            <select v-model="draft.subject_id" :class="input" class="mt-1">
              <option :value="null">None (any subject)</option>
              <option v-for="s in subjects" :key="s.id" :value="s.id">{{ s.name }}</option>
            </select>
          </label>
        </div>
        <label class="block text-xs text-muted">Note (optional)<input v-model="draft.note" placeholder="e.g. paste this first, then the Canvas screenshots" :class="input" class="mt-1" /></label>
        <label class="block text-xs text-muted">
          Prompt
          <textarea v-model="draft.body" rows="14" spellcheck="false" placeholder="Paste the prompt here. Anything in [square brackets] becomes a box to fill in when copying, e.g. [SUBJECT] or [paste the rubric]." :class="input" class="mt-1 font-mono text-xs leading-relaxed" />
        </label>
        <p v-if="blanksOf(draft.body).length" class="text-xs text-muted">
          Blanks you'll fill when copying: <span v-for="b in blanksOf(draft.body)" :key="b.key" class="mr-1 inline-block rounded bg-amber-400/15 px-1.5 py-0.5 text-amber-200">{{ b.label }}</span>
        </p>
        <label class="flex items-center gap-2 text-sm"><input v-model="draft.pinned" type="checkbox" /> ⭐ Pin to the top</label>
        <p v-if="draftError" class="text-sm text-red-300">{{ draftError }}</p>
        <div class="flex justify-end gap-2">
          <button class="rounded-lg border border-line px-4 py-1.5 text-sm hover:border-white/40" @click="draft = null">Cancel</button>
          <button class="rounded-lg bg-accent px-4 py-1.5 text-sm font-semibold text-ink" @click="saveDraft">Save</button>
        </div>
      </div>
      <button
        v-else-if="editing"
        class="mb-5 w-full rounded-xl border-2 border-dashed border-line py-3 font-semibold text-muted hover:border-white/40 hover:text-white"
        @click="startNew"
      >
        + Add prompt
      </button>

      <p v-if="!prompts.length" class="rounded-xl border border-line bg-panel p-6 text-sm text-muted">
        No prompts yet.
        <template v-if="!editing"> Turn on <button class="font-semibold text-accent underline" @click="editMode.on = true">Edit mode</button> to add one.</template>
      </p>
      <p v-else-if="!shown.length" class="text-sm text-muted">Nothing matches those filters.</p>

      <!-- list -->
      <div class="space-y-4">
        <article v-for="p in shown" v-show="draft?.id !== p.id" :key="p.id" class="rounded-xl border bg-panel p-4" :class="p.pinned ? 'border-accent/40' : 'border-line'">
          <div class="flex flex-wrap items-start gap-x-3 gap-y-1">
            <button
              class="text-lg leading-none"
              :class="[p.pinned ? '' : 'opacity-30 grayscale', editing ? 'hover:opacity-100' : 'cursor-default']"
              :title="editing ? (p.pinned ? 'Unpin' : 'Pin to the top') : p.pinned ? 'Pinned' : ''"
              @click="togglePin(p)"
            >
              ⭐
            </button>
            <h2 class="min-w-0 flex-1 font-display text-lg font-bold leading-snug">{{ p.title }}</h2>
            <div class="flex items-center gap-2">
              <span class="hidden whitespace-nowrap font-mono text-xs text-muted sm:inline">edited {{ fmt(p.updated_at) }}</span>
              <button
                class="rounded-lg px-3 py-1.5 text-sm font-semibold text-ink transition"
                :class="st(p.id).copied ? 'bg-green-400' : 'bg-accent'"
                @click="copy(p)"
              >
                {{ st(p.id).copied || (blanksOf(p.body).length ? 'Copy…' : 'Copy') }}
              </button>
            </div>
          </div>
          <div class="mt-2 flex flex-wrap items-center gap-2 text-xs">
            <button class="rounded-full border border-line px-2 py-0.5 text-muted hover:text-white" @click="label = p.label">{{ p.label }}</button>
            <span v-if="subjectById[p.subject_id]" class="rounded-full px-2 py-0.5 font-semibold text-ink" :style="{ background: subjectById[p.subject_id].color }">
              {{ subjectById[p.subject_id].code || subjectById[p.subject_id].name }}
            </span>
            <span v-if="p.note" class="text-muted">· {{ p.note }}</span>
            <span class="font-mono text-muted sm:hidden">· edited {{ fmt(p.updated_at) }}</span>
          </div>

          <!-- fill-in blanks before copying -->
          <div v-if="st(p.id).fill" class="mt-3 space-y-2 rounded-lg border border-amber-400/40 bg-amber-400/5 p-3">
            <p class="text-xs text-amber-200">Fill in the blanks (anything left empty stays as it is):</p>
            <div class="grid gap-2 sm:grid-cols-2">
              <label v-for="b in blanksOf(p.body)" :key="b.key" class="text-xs text-muted" :class="b.multi && 'sm:col-span-2'">
                {{ b.label }}
                <textarea v-if="b.multi" v-model="st(p.id).values[b.key]" rows="4" :placeholder="b.hint" :class="input" class="mt-1" />
                <input v-else v-model="st(p.id).values[b.key]" :placeholder="b.hint" :class="input" class="mt-1" @keydown.enter="copy(p, 'filled')" />
              </label>
            </div>
            <div class="flex justify-end gap-2">
              <button class="rounded-lg border border-line px-3 py-1.5 text-sm hover:border-white/40" @click="copy(p, 'raw')">Copy as is</button>
              <button class="rounded-lg bg-accent px-3 py-1.5 text-sm font-semibold text-ink" @click="copy(p, 'filled')">Copy filled</button>
            </div>
          </div>

          <div class="relative mt-3">
            <pre
              class="overflow-x-auto whitespace-pre-wrap break-words rounded-lg border border-line bg-ink p-3 font-mono text-xs leading-relaxed text-[#d4d4de]"
              :class="!st(p.id).open && lines(p.body) > 12 ? 'max-h-64 overflow-hidden' : ''"
            ><template v-for="(seg, i) in segments(p.body)" :key="i"><mark v-if="seg.blank" class="rounded bg-amber-400/20 px-0.5 text-amber-200">{{ seg.t }}</mark><template v-else>{{ seg.t }}</template></template></pre>
            <div v-if="!st(p.id).open && lines(p.body) > 12" class="pointer-events-none absolute inset-x-px bottom-px h-16 rounded-b-lg bg-gradient-to-t from-ink to-transparent" />
          </div>
          <div class="mt-2 flex items-center gap-4 text-sm">
            <button v-if="lines(p.body) > 12" class="text-muted underline hover:text-white" @click="st(p.id).open = !st(p.id).open">
              {{ st(p.id).open ? 'Show less' : `Show all ${lines(p.body)} lines` }}
            </button>
            <template v-if="editing">
              <button class="ml-auto text-muted underline hover:text-white" @click="startEdit(p)">Edit</button>
              <template v-if="st(p.id).confirmDelete">
                <span class="text-red-300">Delete this prompt?</span>
                <button class="font-semibold text-red-300 underline" @click="remove(p)">Yes, delete</button>
                <button class="text-muted underline" @click="st(p.id).confirmDelete = false">No</button>
              </template>
              <button v-else class="text-red-300 hover:underline" @click="st(p.id).confirmDelete = true">Delete</button>
            </template>
          </div>
        </article>
      </div>
    </LoadState>

    <p v-if="flash" class="fixed bottom-5 right-5 rounded-lg border border-green-500/40 bg-green-500/20 px-4 py-2 text-sm text-green-200">{{ flash }}</p>
  </div>
</template>

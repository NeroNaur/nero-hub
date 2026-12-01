<script setup>
// "Why" (plain-words explanation) + "From your notes" (verbatim quote), when a question has them.
defineProps({ q: Object, compact: Boolean })
</script>

<template>
  <div v-if="q.why || q.explanation" :class="compact ? 'mt-2 space-y-1.5' : 'mt-3 space-y-2'">
    <div v-if="q.why" class="rounded-lg bg-black/25 px-3 py-2">
      <p class="font-mono text-[11px] uppercase tracking-wide text-muted">Why</p>
      <p class="mt-0.5 whitespace-pre-line text-sm leading-relaxed text-white/90">{{ q.why }}</p>
    </div>
    <p v-if="q.explanation" class="text-sm text-white/60">
      <span class="font-mono text-[11px] uppercase tracking-wide text-muted">From your notes:</span>
      “{{ q.explanation.replace(/^["“]+|["”]+$/g, '') }}”
    </p>
  </div>
</template>

-- ============================================================
-- 009: "Why" explanations (plain-words reason for the answer)
-- SQL Editor tab name: "09 - why explanations". Safe to re-run.
-- ============================================================
alter table public.questions      add column if not exists why text;
alter table public.quiz_questions add column if not exists why text;

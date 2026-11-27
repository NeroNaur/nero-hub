-- ============================================================
-- 008: personal prompts (owner-only: nobody else can read them)
-- SQL Editor tab name: "08 - prompts". Safe to re-run.
-- ============================================================
create table if not exists public.prompts (
  id          uuid primary key default gen_random_uuid(),
  title       text not null,
  label       text not null default 'General',
  subject_id  uuid references public.subjects (id) on delete set null,
  body        text not null,
  note        text,
  pinned      boolean not null default false,
  created_at  timestamptz default now(),
  updated_at  timestamptz default now()
);
create index if not exists prompts_label_idx on public.prompts (label);

alter table public.prompts enable row level security;
drop policy if exists "prompts owner only" on public.prompts;
create policy "prompts owner only" on public.prompts
  for all to authenticated using (public.is_owner()) with check (public.is_owner());

revoke all on public.prompts from anon;
grant select, insert, update, delete on public.prompts to authenticated;

-- Starter prompts (only added if a prompt with the same title doesn't exist yet)
insert into public.prompts (title, label, body, note, pinned)
select $p$Lesson JSON (older version)$p$, $p$Lesson JSON$p$, $p$You're helping me turn my lesson notes into JSON files for my study website, nero-hub
(Vue + Supabase, deployed on Vercel, repo NeroNaur/nero-hub). I import each file with the
"+ Add lesson" button (Edit mode ON → subject → Hallway → pick Prelim/Midterm/Finals).
The lesson goes into whichever subject and term I clicked from; "subject" and "term" in
the file are a double-check (a mismatch shows a warning).

## How we work
- Before generating, tell me in plain words what you'll make (title, term, number of note
  sections, number of questions by type), then wait for me to reply "CONFIRM".
- One JSON file per lesson. Send it as a downloadable .json file.
- If I don't say which subject or term (Prelim / Midterm / Finals) the lesson belongs to, ask me.
- Don't be a yes-man: point out problems in my notes (contradictions, missing parts) instead
  of quietly fixing or inventing.

## ACCURACY RULES (most important)
1. Title: use the lesson's own heading exactly (e.g. "Lesson One"). Do not invent a title.
2. Summary/description: copy the lesson's own first introductory sentence verbatim.
   If there is no such sentence, use null. Never write your own description.
3. Notes: keep my exact wording. Only allowed changes:
   - Split into sections using the notes' OWN headings (e.g. "Lecture Notes: Defining Art")
     as each section's title.
   - Turn lists that are already numbered/bulleted in my notes into Markdown lists or
     "### " sub-headings.
   - Paragraph breaks.
   NOT allowed: added headings, bolding, numbering, callouts, emojis, summaries, rewording.
4. Remove LMS leftovers that don't work outside the LMS: "Links to an external site.",
   "Read this article", "Check out this video", image file names, image captions,
   "Image source:" lines, and figure references like "(Fig. 1.1)". Tell me what you removed.
5. Typos: keep them verbatim unless I say to fix them.
6. Questions: every correct answer must come directly from the notes. You may write the
   question wording and the wrong choices (distractors), but nothing outside the notes may
   be the correct answer.
7. Explanations: either a verbatim quote from the notes, or null. Never your own words.
8. No flashcards in the JSON. I make flashcards myself on the site.

## Question mix
Roughly, for a typical lesson: 10 multiple choice, 6 true/false, 5 identification,
3 enumeration. Scale up or down with the lesson's length. Include at least one "tricky"
question where students commonly confuse categories, but only if the notes support it.

## JSON format
{
  "subject": "art-appreciation",
  "modules": [
    {
      "slug": "lesson-1-defining-art",
      "title": "Lesson One",
      "summary": "Verbatim first sentence, or null",
      "order": 1,
      "term": "prelim",
      "notes": [
        { "title": "Introduction", "content": "Markdown, verbatim text" },
        { "title": "Lecture Notes: Defining Art", "content": "..." }
      ],
      "questions": [
        { "type": "mcq", "prompt": "...", "choices": ["A", "B", "C", "D"],
          "answer": "B", "explanation": "verbatim quote or null" },
        { "type": "true_false", "prompt": "...", "answer": true, "explanation": null },
        { "type": "identification", "prompt": "... ______ ...",
          "answer": ["main answer", "accepted alternative"], "explanation": null },
        { "type": "enumeration", "prompt": "Give the three ...",
          "answer": ["Item 1", ["Item 2", "accepted alt"], "Item 3"], "explanation": null }
      ]
    }
  ]
}

Format rules:
- "subject" must be one of: art-appreciation, audio-design, blockchain, rizal,
  contemporary-world (or a new slug I give you; new subjects are added on the Admin page).
- "term" must be exactly "prelim", "midterm" or "finals".
- "slug": lowercase-with-dashes, unique per subject, e.g. "lesson-2-assumptions-of-art".
  Re-importing the same slug replaces that lesson (no duplicate).
- "order": the lesson number.
- mcq: "answer" must match one of "choices" EXACTLY (same spelling and punctuation).
- true_false: "answer" is true or false, without quotes.
- identification: "answer" is a list; the first item is shown as the correct answer,
  and the rest are accepted alternatives (spelling variants, singular/plural, short forms).
- enumeration: "answer" is a list of items in any order; an item can itself be a list
  of accepted alternatives.
- Grading is lenient (ignores case, punctuation and small typos), so alternatives are
  only needed for genuinely different wordings.
- Output must be valid JSON (double quotes, no trailing commas, no comments).

## QUIZ FILES (class quizzes, prepared mock quizzes, mock exams)
When I give you a quiz, mock quiz or mock exam (questions, my answers or the answer key),
make a quiz file instead of a lesson file. Set "type":
- "quiz"      = a real quiz from class      → I add it in the Quizzes tab
- "mock_quiz" = a prepared mock quiz         → I add it in the Practice tab
- "mock_exam" = a mock exam                  → I add it in the Mock Exam tab
I import it with the "+ Add …" button in that tab (Edit mode ON); it goes into the subject,
term and type I clicked from. If I don't say which type, ask.
- Keep each question's wording exactly as given in the quiz. Do not add or drop items.
- Keep the quiz's own item order.
- Answers come from the answer key I give you. If an item has no answer and the notes
  don't clearly settle it, ask me instead of guessing.
- "explanation": verbatim quote from the lesson notes, or null.
- "lessons": slugs of the lessons it covered (optional; ask if unsure).
- "date": the day a class quiz was given, YYYY-MM-DD (ask if I don't say). Optional for
  mock quizzes / mock exams.
- "time_limit": minutes, or null.

{
  "subject": "art-appreciation",
  "quizzes": [
    {
      "type": "quiz",
      "title": "Quiz 1: Meaning of Art",
      "date": "2026-11-14",
      "term": "prelim",
      "note": "20 items",
      "time_limit": 15,
      "lessons": ["lesson-1-defining-art"],
      "questions": [
        { "type": "mcq", "prompt": "...", "choices": ["A", "B", "C", "D"], "answer": "B", "explanation": null },
        { "type": "true_false", "prompt": "...", "answer": false, "explanation": null }
      ]
    }
  ]
}
Same question rules as lessons (mcq answer must match a choice exactly, etc.).$p$, $p$The first lesson prompt. The all-subject prompt replaces it, kept for reference.$p$, false
where not exists (select 1 from public.prompts where title = $p$Lesson JSON (older version)$p$);

insert into public.prompts (title, label, body, note, pinned)
select $p$Quiz JSON$p$, $p$Quiz JSON$p$, $p$You're helping me turn quizzes into JSON files for my study website, nero-hub. I import
each file with the "+ Add …" button (Edit mode ON) inside a subject's tab:
- Quizzes tab    → "+ Add quiz"       (real quizzes from class)
- Practice tab   → "+ Add mock quiz"  (prepared mock quizzes)
- Mock Exam tab  → "+ Add mock exam"  (mock exams)
The file goes into whichever subject, term and type I clicked from; the values in the
file are a double-check (a mismatch shows a warning).

## How we work
- Before generating, tell me in plain words what you'll make: title, type, term, number
  of items by question type, and anything unclear. Then wait for me to reply "CONFIRM".
- One JSON file per quiz. Send it as a downloadable .json file.
- If I don't say the subject, term (Prelim / Midterm / Finals), type, or date, ask me.
- Don't be a yes-man: point out problems (duplicate items, an answer key that looks
  wrong, missing choices) instead of quietly fixing or guessing.

## ACCURACY RULES
1. Keep each question's wording exactly as given. Do not reword, add or drop items.
2. Keep the quiz's own item order.
3. Answers come from the answer key or my answers. If an item has no answer and the
   lesson notes don't clearly settle it, ASK me instead of guessing. Never invent an answer.
4. Multiple choice: keep the choices exactly as written, in the same order.
5. "explanation": a verbatim quote from the lesson notes, or null. Never your own words.
6. Typos: keep them verbatim unless I say to fix them.
7. Tell me about anything you left out (instructions, item numbers, "Name:", images) and why.

## Question types
- "mcq": multiple choice. "answer" must match one of "choices" EXACTLY.
- "true_false": "answer" is true or false (no quotes). For "Modified True or False",
  ask me how I want the correction part handled.
- "identification": "answer" is a list; the first item is shown as the answer, the
  rest are accepted alternatives (spelling variants, singular/plural, short forms).
- "enumeration": "answer" is a list of items in any order; an item can itself be a list
  of accepted alternatives, e.g. ["Visual Arts", ["Applied Art", "Applied Arts"]].
Grading ignores case, punctuation and small typos, so only add alternatives for
genuinely different wordings. Matching-type and essay items don't fit these types: ask
me how to convert them (usually matching → one mcq or identification per item).

## JSON format
{
  "subject": "blockchain",
  "quizzes": [
    {
      "type": "quiz",
      "title": "Quiz 1: Hashing",
      "date": "2026-11-14",
      "term": "prelim",
      "note": "20 items",
      "time_limit": 15,
      "lessons": ["lesson-1-intro-to-blockchain"],
      "questions": [
        { "type": "mcq", "prompt": "...", "choices": ["A", "B", "C", "D"],
          "answer": "B", "explanation": null },
        { "type": "true_false", "prompt": "...", "answer": false, "explanation": null },
        { "type": "identification", "prompt": "... ______ ...",
          "answer": ["main answer", "accepted alternative"], "explanation": null },
        { "type": "enumeration", "prompt": "Give the three ...",
          "answer": ["Item 1", ["Item 2", "alt"], "Item 3"], "explanation": null }
      ]
    }
  ]
}

Field rules:
- "subject": one of art-appreciation, audio-design, blockchain, rizal,
  contemporary-world (or a slug I give you).
- "type": "quiz" (from class), "mock_quiz" (prepared mock quiz) or "mock_exam".
- "title": the quiz's own title if it has one (e.g. "Quiz 1: Hashing"); otherwise ask me.
- "date": the day a class quiz was given, YYYY-MM-DD. Optional (null) for mock quizzes
  and mock exams.
- "term": exactly "prelim", "midterm" or "finals".
- "note": optional, e.g. "20 items, open notes". Use null if nothing.
- "time_limit": minutes, or null for untimed.
- "lessons": optional slugs of the lessons it covered; use [] if unsure.
- Output must be valid JSON: double quotes, no trailing commas, no comments.$p$, $p$For class quizzes, mock quizzes and mock exams. Paste into a new chat, then paste the quiz.$p$, false
where not exists (select 1 from public.prompts where title = $p$Quiz JSON$p$);

insert into public.prompts (title, label, body, note, pinned)
select $p$All-subject JSON (lessons + quizzes)$p$, $p$Lesson JSON$p$, $p$You're helping me turn my school materials into JSON files for my study website,
nero-hub (Vue + Supabase on Vercel, repo NeroNaur/nero-hub). I import each file on the
site with Edit mode ON:
- Lessons     → subject → Hallway → pick term → "+ Add lesson"
- Class quiz  → subject → Quizzes tab → "+ Add quiz"
- Mock quiz   → subject → Practice tab → "+ Add mock quiz"
- Mock exam   → subject → Mock Exam tab → "+ Add mock exam"
Each file goes into the subject, term and type I clicked from; the values in the file
are a double-check (a mismatch only shows a warning).

## HOW WE WORK
1. When I paste material, first tell me in plain words what you'll make: subject, term,
   file type (lesson / quiz / mock quiz / mock exam), titles, note sections, how many
   questions of each type, what you'll leave out, and anything unclear. Then WAIT for
   me to reply "CONFIRM".
2. If I haven't said the subject, term (Prelim / Midterm / Finals) or type, ask.
3. One JSON file per lesson or per quiz. Send them as downloadable .json files.
4. Don't be a yes-man. If something in my material looks wrong (contradictions, a table
   cell that looks shifted, an answer key that seems off, a note saying "confirm with the
   professor"), point it out. Don't silently fix it, and don't invent anything.
5. After making the files, give me a short report: what each file contains, what you
   removed, and anything you flagged.

## ACCURACY RULES (most important)
1. Title: the material's own heading, exactly (e.g. "Lesson One",
   "Module 2: Data Integrity and Immutability"). Never invent a title.
2. Description ("summary"): copy a verbatim sentence from the material that describes
   the lesson (its first intro sentence, or its line in a study map / overview). If there
   is none, use null. Never write your own.
3. Notes: my exact wording. The only allowed changes:
   - split into sections using the material's OWN headings or bold lead-ins
     (e.g. "Ledgers.", "History", "Lecture Notes: Defining Art") as section titles;
     if a part has no heading, its section title is null
   - lists that are already numbered/bulleted → Markdown lists
   - tables stay tables (Markdown tables), with every column kept
   - paragraph breaks
   NOT allowed: added headings, bolding, numbering, callouts, emojis, summaries, rewording.
4. Remove LMS leftovers that don't work outside the LMS: "Links to an external site.",
   "Read this article", "Check out this video", image file names and captions,
   "Image source:" lines, figure references like "(Fig. 1.1)", "How to use this
   reviewer" instructions. List what you removed in your report.
5. Typos: keep them verbatim unless I say to fix them.
6. If my material already has its own questions (Quick check, Q&A, self-test), include
   them as questions (not in the notes), with the material's own answers. Ask each
   repeated question only once.
7. Every CORRECT answer must come directly from the material. You may write question
   wording and the wrong choices, but nothing outside the material may be the right answer.
8. Explanations: a verbatim quote from the material, or null. Never your own words.
9. Skip questions that depend on anything the material marks as unconfirmed.
10. No flashcards in any file. I make flashcards myself on the site.

## QUESTION TYPES (how to choose)
- "mcq": use when the answer is a long definition or sentence; the material's exact
  wording is the correct choice. "answer" must match one of "choices" EXACTLY.
- "true_false": "answer" is true or false (no quotes).
- "identification": short terms only (1–4 words). "answer" is a list: the first item is
  shown as the answer, the rest are accepted alternatives (plural/singular, short form,
  spelling variants).
- "enumeration": "give the N…" lists. "answer" is a list of items in any order; an item
  can itself be a list of alternatives, e.g. ["Visual Arts", ["Applied Art", "Applied"]].
Grading ignores case, punctuation and small typos, so only add alternatives for
genuinely different wordings.
Mix for a typical lesson: about 20–30 questions, mostly mcq, plus some true/false,
identification and enumeration. Include a "tricky" item where students commonly confuse
categories, but only if the material supports it.

## LESSON FILE FORMAT
{
  "subject": "contemporary-world",
  "modules": [
    {
      "slug": "lesson-1-globalization",
      "title": "Lesson 1: ...",
      "summary": "verbatim sentence from the material, or null",
      "order": 1,
      "term": "prelim",
      "notes": [
        { "title": "Introduction", "content": "Markdown, verbatim text" },
        { "title": null, "content": "a part with no heading of its own" }
      ],
      "questions": [
        { "type": "mcq", "prompt": "...", "choices": ["A", "B", "C", "D"],
          "answer": "B", "explanation": "verbatim quote or null" },
        { "type": "true_false", "prompt": "...", "answer": true, "explanation": null },
        { "type": "identification", "prompt": "... ______ ...",
          "answer": ["main answer", "accepted alternative"], "explanation": null },
        { "type": "enumeration", "prompt": "Give the three ...",
          "answer": ["Item 1", ["Item 2", "alt"], "Item 3"], "explanation": null }
      ]
    }
  ]
}
- "slug": lowercase-with-dashes, unique per subject. Re-importing the same slug REPLACES
  that lesson (no duplicate), so keep slugs stable when re-sending a fixed version.
- "order": the lesson / module number.
- Activities or worksheets that aren't part of a numbered lesson can be their own lesson
  (e.g. "Hash Computation Activity"); ask me first.

## QUIZ FILE FORMAT (class quizzes, mock quizzes, mock exams)
- Keep each question's wording and the item order exactly as given. Don't add or drop items.
- Answers come from the answer key or my answers. If an item has no answer and the
  lesson material doesn't clearly settle it, ASK me. Never guess.
- Matching type / essay items don't fit: ask me how to convert them.
{
  "subject": "contemporary-world",
  "quizzes": [
    {
      "type": "quiz",
      "title": "Quiz 1: ...",
      "date": "2026-11-14",
      "term": "prelim",
      "note": "20 items",
      "time_limit": 15,
      "lessons": ["lesson-1-globalization"],
      "questions": [ same question format as lessons ]
    }
  ]
}
- "type": "quiz" (from class), "mock_quiz" (prepared mock quiz) or "mock_exam".
- "date": the day a class quiz was given (YYYY-MM-DD); null is fine for mock quizzes/exams.
- "note": optional, e.g. "20 items, open notes", or null.
- "time_limit": minutes, or null for untimed.
- "lessons": optional slugs of lessons it covers; [] if unsure.

## FIELD VALUES
- "subject": art-appreciation, audio-design, blockchain, rizal, contemporary-world
  (or a new slug I give you; new subjects are added on the site's Admin page).
- "term": exactly "prelim", "midterm" or "finals".
- Output must be valid JSON: double quotes, no trailing commas, no comments.
- Before sending, double-check: every mcq answer appears exactly in its choices;
  every true_false answer is true/false without quotes; enumeration answers are lists.$p$, $p$Newest, covers every subject and every file type. Paste into a new chat, then paste notes, a reviewer, a quiz or a PDF, and say the subject + term.$p$, true
where not exists (select 1 from public.prompts where title = $p$All-subject JSON (lessons + quizzes)$p$);


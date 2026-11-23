# LevelUp by FMT — design

Date: 2026-11-23 · Status: draft for approval

## Intent

Turn Pixel Arcade into **LevelUp**, an educational game product from FMT (Find My Tutor, findmytutorindia.com — an Aligarh-based tutoring marketplace serving India and the Gulf). Students in classes 1–10 play short, addictive learning games — modelled on the "Sums" game the owner liked: fast questions, a timer, streaks, pixel rewards — in Maths, English (grammar, speaking, writing), Science (Physics / Chemistry / Biology split for classes 9–10) and General Knowledge, matched to their class.

Why: a fun, free front door for FMT families; progress tied to an account so students come back, and parents can later be pointed to FMT tutoring.

Lives at **levelup.findmytutorindia.com** (web + API). The Android Flutter app is the second client.

## Goals

- Cute, kid-friendly onboarding: a mascot greets the child, asks their **name**, then **class**, then an **email** (no verification at signup).
- Instant guest account; progress always saved to the server. Later, a gentle "Save your progress" prompt verifies the email, which also enables logging in on another device / the web.
- 20 learning games, each tuned to the student's class.
- Two clients sharing one backend:
  - **Web** (Next.js + Tailwind + MongoDB): its own design — FMT's light look blended with the pixel language.
  - **Flutter app**: keeps today's dark pixel-arcade look, feel, physics, sounds, coins, faces and chest; swaps the arcade games for learning games; calls the web API.
- Questions served by the API; app caches them so games still work offline and syncs runs later.

## Non-goals (v1)

- No teacher/parent dashboards, leaderboards, chat, payments or tutor booking (a link to FMT is enough).
- No iOS build (Flutter code stays portable).
- No admin CMS for questions; the bank is seeded from JSON files in the repo.
- No pronunciation scoring from audio — speaking is judged from the speech-to-text transcript.

## Anti-goals (would make it a failure even if it works)

- Wrong answers in the question bank (a kids' learning product that teaches mistakes).
- Collecting more child data than name, class and an email.
- Games that feel like worksheets. Every game must keep the arcade juice: timer pressure, streaks, sounds, pixel rewards.
- Blocking play on network or email verification.

## Constraints

- Stack fixed by owner: Next.js (App Router) + Tailwind + MongoDB for web and API; Flutter for Android.
- Subdomain: `levelup.findmytutorindia.com`.
- Children's data: India's DPDP Act 2023 requires verifiable parental consent to process children's personal data. The email step is therefore framed as **"a grown-up's email"**, with a consent checkbox, and it can be skipped (guest only).
- Existing Flutter engine (pixel sprites, PixelStage, springs, Sfx, Store, coins/faces/chest) is kept.

## Approaches considered

1. **Flutter Web for the web games, Next.js for landing + API.** One game codebase. Rejected by the owner: the web must look and feel different.
2. **Separate React web app + Flutter app over one Next.js API (chosen).** The web gets its own FMT-styled UX. The cost is two game implementations, contained by building games as a small set of shared **engines** (question formats), with the 20 games as configs over them. Logic that must match on both clients (Maths question generation, scoring, coins) lives **on the server**.
3. **Supabase or a separate backend service.** Rejected: the owner fixed Next.js + Mongo.

## Architecture

```
levelup.findmytutorindia.com  (Next.js on Vercel, MongoDB Atlas)
├── /                 landing (FMT style + pixel art), CTA "Start playing"
├── /start            onboarding (mascot → name → class → grown-up email)
├── /play             game hub for the student's class, by subject
├── /play/[game]      a game
├── /progress         stars, bests, mastery by subject/topic
├── /save             verify email with a 6-digit code  ·  /login (code login)
└── /api/v1/*         JSON API used by web and Flutter
```

Repo: the Flutter app stays at the repo root (`lib/`), and the web app goes in `web/`. Question seed files live in `web/content/*.json`.

### Data (MongoDB)

- `students`: `{ _id, name, grade (1–10), email?, emailVerified, consent, tokenHash, coins, face, faces[], streak{day,count}, bests{game:score}, mastery{topic:{c,t}}, createdAt, lastSeen }`
- `questions`: `{ _id, subject: maths|english|science|gk, strand: grammar|speaking|writing|physics|chemistry|biology|general|…, topic, gradeMin, gradeMax, kind, prompt, options[], answer, explanation, difficulty 1–3 }`
- `runs`: `{ studentId, game, grade, score, correct, total, durationMs, answers:[{q, ok}], createdAt }`
- `codes`: `{ email, studentId, codeHash, purpose: verify|login, expiresAt }` (TTL index)

### Auth

- `POST /students` returns an opaque random **token** (only its SHA-256 is stored). Clients send `Authorization: Bearer <token>`.
- Verify / login: a 6-digit code is emailed (SMTP via env vars; logged to the console until configured). After `verify`, the email is marked verified. `login` on a new device issues a fresh token for that student. Codes rather than links, so no deep links are needed in the app.

### API v1

| Method | Path | Purpose |
|---|---|---|
| POST | /students | create guest `{name, grade, email?, consent}` → `{token, student}` |
| GET / PATCH | /me | profile; update name, grade, face, email |
| GET | /questions?game=&n=20 | questions for that game and the student's grade. Maths is generated server-side; other subjects are sampled from the bank, avoiding recent repeats. Answers are included so play stays instant. |
| POST | /runs | submit a finished run → `{coinsEarned, best, newBest, streak}`; updates mastery |
| GET | /progress | bests, stars, mastery by subject/topic, last 7 days |
| POST | /auth/code | `{email, purpose}` send code |
| POST | /auth/verify | `{email, code, purpose}` → verifies, or returns a new token for login |

Basic per-IP and per-student rate limits on `/auth/code`. Inputs are validated with small hand-written checks (no schema library).

## The 20 games

Built on **7 engines**. Each game = engine + content source + name + pixel icon + a small twist.

| Engine | Mechanic |
|---|---|
| Sprint | statement shown, tap RIGHT / WRONG before the timer ends (the Sums model) |
| Pick | question + 4 answers, tap one; timer and streak |
| Pop | answers float or fall as bubbles, tap the right one |
| Order | tap words or tiles into the correct order |
| Match | pair up left/right items |
| Sort | flick items into 2–3 buckets |
| Spell | build the word from letter tiles |


| # | Game | Subject | Engine | Content |
|---|---|---|---|---|
| 1 | Sums | Maths | Sprint | generated: +,−,×,÷ → fractions → integers → algebra by class |
| 2 | Number Pop | Maths | Pop | generated arithmetic |
| 3 | Compare | Maths | Sprint (<, =, >) | generated numbers, fractions, decimals |
| 4 | Times Rush | Maths | Pick | generated tables → squares, cubes, powers |
| 5 | Shape Quiz | Maths | Pick | bank: geometry, measurement, mensuration, trig values (9–10) |
| 6 | Fix It | English grammar | Pick | bank: spot the error |
| 7 | Word Order | English grammar | Order | bank: build the sentence |
| 8 | Fill the Gap | English grammar | Pick | bank: tenses, articles, prepositions |
| 9 | Spell It | English | Spell | bank: grade word lists |
| 10 | Word Match | English | Match | bank: synonyms, antonyms |
| 11 | Word Sort | English grammar | Sort | bank: parts of speech |
| 12 | Missing Number | Maths | Pick | generated: find the blank in an equation or sequence |
| 13 | Tense Twister | English grammar | Pick | bank: choose the right verb form |
| 14 | Odd Word Out | English vocabulary | Pick | bank: which word does not belong |
| 15 | True or False | Science | Sprint | bank: science facts by class (Physics/Chem/Bio strands for 9–10) |
| 16 | Lab Sort | Science | Sort | bank: living/non-living, metal/non-metal, acid/base, … |
| 17 | Science Quiz | Science | Pick | bank: by strand and class |
| 18 | Element Match | Science | Match | bank: symbols ↔ names, units ↔ quantities, organs ↔ functions |
| 19 | GK Rush | GK | Pick | bank: India and world general knowledge by class band |
| 20 | Capitals | GK | Match | bank: states ↔ capitals, countries ↔ capitals |

Every game: ~60–90 s run, streak multiplier, explanation shown on a miss, coins scaled by accuracy, mastery updated per topic, how-to-play card, in-game hints. Games outside a student's class (e.g. Science strands below class 9) show grade-appropriate content automatically.

### Question bank (v1)

About 1,500 hand-checked items across English, Science and GK in class bands (1–2, 3–5, 6–8, 9, 10), aligned to the NCERT syllabus. Written as JSON by content agents, then spot-checked by a review pass with explanations for each answer. Maths needs no bank (generated).

## Flutter app

- Look and engine unchanged (dark pixel arcade, Doto + Space Mono, springs, sounds, faces, chest).
- New onboarding: mascot **"Pixi"** (the pixel face) types a cute greeting → name → class picker → grown-up email + consent (skippable).
- Home: Pixi + coins + "Save your progress" banner until verified; games grouped by subject for the student's class.
- 7 engine widgets + game configs replace the 20 arcade games.
- API client (`http` package) with token in `shared_preferences`; question pool cached per game; runs queued offline and posted when back online.
- API base URL via `--dart-define=API_BASE`.

## Web app design

- FMT light look: white / `#f8fafc` surfaces, `#0a1628` headings, `#374151` body, FMT orange `#fc5b39` and navy `#024bad` accents, teal `#4ea1a7` sparingly; **Bricolage Grotesque** for UI, **Doto** dot-matrix for scores and numbers; rounded-2xl cards, pill buttons.
- Pixel language on top: crisp SVG sprites (ported from the Flutter sprites as `lib/sprites.ts`, three/four inks), pixel build-in, the pixelate morph, a dot-matrix backdrop in game areas, and the Pixi mascot.
- Games as React client components on `<canvas>` or SVG, with Framer-free CSS and requestAnimationFrame springs. Responsive: phone-first, with a centred play area on desktop.
- Landing: hero with Pixi, subject cards, "how it works", and an FMT block ("Need a tutor? Free first class →" findmytutorindia.com).

## Delivery phases

1. **Backend**: Next app, Mongo models, students/auth/codes, questions (Maths generators + bank sampling), runs/progress, seed script; API tests.
2. **Content**: question bank JSON for English, Science and GK, plus a review pass.
3. **Flutter**: onboarding, API client + cache + offline queue, 7 engines, 20 games, save-progress flow.
4. **Web**: landing, onboarding, hub, 7 engines in React, 20 games, progress, save/login.

## Decided by owner

Name LevelUp; subdomain levelup.findmytutorindia.com; Next.js + Tailwind + MongoDB; web design separate (FMT-like + pixel); Flutter keeps today's design and uses the web backend; classes with English (grammar, speaking, writing), Science (Physics/Chem/Bio for 9–10), Maths, GK; email asked at signup without verification, verified later to save progress.

## Builder's calls (marked as proposals)

CBSE/NCERT alignment and class bands; the 8-engine structure and the 20-game list; server-side Maths generation; 6-digit email codes instead of magic links; a pluggable SMTP mailer; DPDP framing of the email as a grown-up's; mascot name "Pixi"; Vercel + Atlas hosting; repo layout with `web/` beside the Flutter app.

## Owner answers after builder check (2026-11-23)

- **Answer quality:** questions are written by AI and verified by a second, independent AI pass; disputed items are dropped. A review sheet (CSV) is exported for an FMT tutor to spot-check and approve before launch.
- **Standalone:** own accounts and database. The only link to FMT is a "Free first class" call to action to findmytutorindia.com.
- **Release as a slice first:** backend + onboarding + 5 games (Sums, Fill the Gap, True or False, GK Rush, Spell It) on **both** app and web, playable end to end. Then the other 15.
- **Speaking, writing and AI marking are out of scope for now.** Spelling (Spell It) covers writing; all other games are multiple-choice-style formats (Sprint, Pick, Pop, Order, Match, Sort, Spell). Phase 5 and `/evaluate` are dropped, and no Anthropic key is needed.
- **Hosting:** the owner has MongoDB Atlas and Vercel + DNS. There is no email provider yet, so verification codes go through a small pluggable mailer: SMTP via env vars (e.g. FMT's mail server), logged to the console until configured.

## Settled after builder check (builder's calls)

- **Consent.** The guest path stores a first name or nickname only, plus class. Email entry carries a consent line covering progress storage. Verifying the email with the code acts as the grown-up's confirmation. A legal review of the privacy text is recommended before public launch.
- **App ID.** A new FMT identity: `in.findmytutorindia.levelup`, app name "LevelUp". Play Store Families policy is respected: no ads or analytics SDKs, a clear mic-permission rationale, and a privacy policy page at `/privacy`.
- **Development.** Runs against `MONGODB_URI` (local or Atlas). Tests use an in-memory Mongo. Email codes are logged to the console until SMTP is configured.

## Left to the builder

Exact difficulty curves, coin formula, timer lengths, sprite art for the 20 icons, landing copy, and API error shapes.

# LevelUp slice (backend + onboarding + 5 games on app and web) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A student can sign up (name, class, optional grown-up email), play 5 class-matched learning games (Sums, Fill the Gap, True or False, GK Rush, Spell It) on the Android app and on the web, have runs, coins, bests and streak saved to the server, and later verify the email to keep their progress or log in elsewhere.

**Architecture:** One Next.js 16 app (`levelup-web`) serves the website and a JSON API at `/api/v1`, backed by MongoDB. Maths questions are generated on the server; other questions are sampled from a seeded bank. The Flutter app (`levelup-app`, this repo) keeps its pixel engine and look, replaces the arcade games with three learning engines (Sprint, Pick, Spell), and talks to the API with a cache and offline run queue. The web has its own FMT-styled UI with the same three engines in React.

**Tech Stack:** Next.js 16.4 (App Router, route handlers), React, Tailwind CSS 4.3 (`@tailwindcss/postcss`), MongoDB Node driver 7.9, nodemailer 10, Vitest 5 + mongodb-memory-server 11 · Flutter 3.47 / Dart 3.13, `http`, `shared_preferences`, existing `flutter_soloud`.

**Spec:** `docs/superpowers/specs/2026-11-23-levelup-design.md` (a copy is in levelup-web at `docs/levelup-design.md`).

## Global Constraints

- Web repo: `C:\other-projects\levelup-web` (remote `levelup-web`). App repo: `C:\other-projects\pixel-games` (remote `levelup-app`). The folders are owned by another Windows user, so every git command runs as `git -c safe.directory=<repo path> ...`.
- Classes are integers `1..10`. Subjects: `maths | english | science | gk`.
- Name: trimmed, 1–20 characters, any script (Hindi etc. allowed), whitespace-only rejected. Only a first name or nickname is asked for.
- Email optional at signup; if given, `consent: true` is required. Verification uses 6-digit codes that expire after 10 minutes, with at most 5 attempts per code.
- Token: 32 random bytes, base64url; the DB stores only its SHA-256 hex. Sent as `Authorization: Bearer <token>`.
- Streak days are counted in IST (`Asia/Kolkata`).
- Coins for a run: `correct + (total > 0 && correct / total >= 0.8 ? 5 : 0) + (newBest ? 5 : 0)`. The server is the source of truth; clients show the same formula locally.
- No email provider yet: send through nodemailer if `SMTP_URL` is set, otherwise log `[code] <email> <code>` to the console.
- Web palette: surface `#f8fafc`, heading `#0a1628`, body `#374151`, border `#e2e8f0`, orange `#fc5b39`, navy `#024bad`, teal `#4ea1a7`. Fonts: Bricolage Grotesque (UI) and Doto (numbers/scores). Rounded-2xl cards, pill buttons.
- App keeps its dark pixel look and inks (`C.orange`, `C.ink`, `C.white`, `C.blue`), Doto + Space Mono, sounds, faces, coins and chest.
- App identity: name "LevelUp", applicationId `in.findmytutorindia.levelup` (Kotlin namespace stays `com.pixelarcade.pixel_arcade`).
- No new dependencies beyond those listed in Tech Stack.

## Review Focus

1. **Duplicate run submission** (the offline queue retries after a timeout, but the server already saved it): coins must not double. Clients send a `runId` (UUID); the server ignores a repeat. Test in Task 5.
2. **Stale or invalid token** (DB reset, student deleted): the API returns 401, and both clients clear the token and return to onboarding instead of crashing. Tests in Task 8 (app) and Task 13 (web).
3. **Class changed in settings**: the next questions must follow the new class at once. The app's cache is keyed by `game + grade`. Tests in Task 4 (server) and Task 8 (app).
4. **Odd names** (emoji, Hindi, 40 characters, spaces only): accept unicode and trim, reject empty or more than 20 characters with a friendly message. Test in Task 2.
5. **Verifying an email already verified by another student**: reply `409 email_in_use` so the client offers "Log in instead". Test in Task 6.

---

## Part A — API (levelup-web)

### Task 1: Scaffold Next.js app, DB access and test harness

**Files:**
- Create: `package.json`, `next.config.ts`, `tsconfig.json`, `postcss.config.mjs`, `app/layout.tsx`, `app/globals.css`, `app/page.tsx` (placeholder), `.gitignore`, `.env.example`
- Create: `lib/db.ts`, `test/setup.ts`, `vitest.config.ts`
- Test: `test/db.test.ts`

**Interfaces:**
- Produces: `getDb(): Promise<Db>` (MongoDB `Db` named `levelup`, client cached on `globalThis` per URI); `test/setup.ts` starts a `MongoMemoryServer`, sets `process.env.MONGODB_URI`, and exports `resetDb(): Promise<void>` (drops the DB).

- [ ] **Step 1:** Scaffold with `npx create-next-app@16 . --ts --tailwind --app --eslint --no-src-dir --import-alias "@/*" --use-npm` (keep README.md and docs/). Add deps `mongodb@7 nodemailer@10` and dev deps `vitest@5 mongodb-memory-server@11 @types/nodemailer`. Script `"test": "vitest run"`. `.env.example` lists `MONGODB_URI=`, `SMTP_URL=`, `MAIL_FROM="LevelUp by FMT <levelup@findmytutorindia.com>"`.
- [ ] **Step 2: Write the failing test** `test/db.test.ts`: `getDb()` resolves; `(await getDb()).command({ ping: 1 })` returns `{ ok: 1 }`; two calls return the same `Db` instance.
- [ ] **Step 3:** Run `npm test`. Expected: FAIL (`lib/db` not found).
- [ ] **Step 4:** Implement `lib/db.ts`. Create indexes once on first connect: `students.tokenHash` unique; `students.email` unique sparse; `codes.expiresAt` TTL 0; `runs.runId` unique; `runs {studentId:1, game:1, createdAt:-1}`.
- [ ] **Step 5:** Run `npm test` → PASS; `npm run build` → success.
- [ ] **Step 6:** Commit: `feat: scaffold Next.js app with MongoDB and test harness`.

### Task 2: Students, tokens, /students and /me

**Files:**
- Create: `lib/auth.ts`, `lib/validate.ts`, `lib/http.ts`, `app/api/v1/students/route.ts`, `app/api/v1/me/route.ts`
- Test: `test/students.test.ts`

**Interfaces:**
- Consumes: `getDb`.
- Produces:
  - `newToken(): { token: string; hash: string }`, `hashToken(t: string): string`
  - `requireStudent(req: Request): Promise<Student>`: throws `HttpError(401,'unauthorized')`
  - `class HttpError extends Error { status: number; code: string }`; `json(data, status=200)`; `handle(fn)` wraps a route and turns an `HttpError` into `{error: code, message}` JSON.
  - `cleanName(v: unknown): string`: throws `HttpError(400,'bad_name')`. `cleanGrade(v): number`: `bad_grade`. `cleanEmail(v): string | undefined`: `bad_email`.
  - `type Student = { _id: ObjectId; name: string; grade: number; email?: string; emailVerified: boolean; consent: boolean; tokenHash: string; coins: number; face: number; faces: number[]; streak: { day: string; count: number }; bests: Record<string, number>; mastery: Record<string, { c: number; t: number }>; createdAt: Date; lastSeen: Date }`
  - `publicStudent(s: Student)`: everything except `tokenHash`, with `id` as a string.
  - `POST /api/v1/students {name, grade, email?, consent?}` → `201 {token, student}`. `GET /api/v1/me` → `{student}`. `PATCH /api/v1/me {name?, grade?, face?}` → `{student}`.

- [ ] **Step 1: Write failing tests:**
  - create `{name:'  Aarav ', grade:4}` → 201, `student.name === 'Aarav'`, `coins === 0`, `emailVerified === false`, token length ≥ 40
  - name `'आरव'` accepted
  - name `'   '` → 400 `bad_name`; a 21-character name → 400 `bad_name`
  - grade `0`, `11`, `'4'` → 400 `bad_grade`
  - email without `consent:true` → 400 `consent_required`; bad email → 400 `bad_email`
  - `GET /me` with no token, or a garbage token → 401 `unauthorized`
  - `PATCH /me {grade:7}` → `student.grade === 7`; `PATCH {face:3}` updates face only if `3` is in `faces`, else 400 `face_locked`
- [ ] **Step 2:** Run `npm test` → FAIL.
- [ ] **Step 3:** Implement. New students start with `faces: [0]`, `face: 0`, `streak: {day:'', count:0}`, `bests: {}`, `mastery: {}`. The `/me` routes update `lastSeen`.
- [ ] **Step 4:** Run `npm test` → PASS.
- [ ] **Step 5:** Commit: `feat: guest students, bearer tokens, /students and /me`.

### Task 3: Server-side Maths generator for Sums

**Files:**
- Create: `lib/maths.ts`, `lib/rng.ts`
- Test: `test/maths.test.ts`

**Interfaces:**
- Produces:
  - `type Question = { id: string; kind: 'tf' | 'mcq' | 'spell'; prompt: string; options?: string[]; answer: string; explanation?: string; topic: string }`, exported from `lib/questions-types.ts` (create it here)
  - `mulberry32(seed: number): () => number`
  - `genSums(grade: number, n: number, rand?: () => number): Question[]`: kind `'tf'`, prompt like `"7 + 5 = 13"`, answer `'true' | 'false'`, ids `gen:sums:<grade>:<i>:<seed>`, topic per curve step

Curve (topic in brackets):
- 1: a+b, sums ≤ 20 (addition)
- 2: ±, ≤ 100 (add-sub)
- 3: × tables ≤ 10, ± ≤ 1000 (times)
- 4: ×, exact ÷ (multiply-divide)
- 5: decimal ± with 1 dp, same-denominator fractions (decimals-fractions)
- 6: integer ±, fraction ± (integers)
- 7: integer ×, one-step equations `x + 5 = 12 → x = 7` (equations)
- 8: squares, cubes, powers of 10 (exponents)
- 9: square roots of perfect squares, identity values like `(a+b)²` for small a, b (algebra)
- 10: standard trig values (`sin 30° = 1/2`) and roots of simple quadratics (trig-quadratics)

Wrong statements are off by a small, plausible amount (±1, ±2, ±10, or a wrong trig value), never equal to the true value.

- [ ] **Step 1: Write failing tests:** for every grade 1–10, `genSums(g, 200, mulberry32(g))` returns 200 items; each item's statement truth equals its answer (expose `__evalSums(prompt): boolean`, which parses the prompt, for tests); 35–65% are `'true'`; all prompts are unique within a batch of 20; grade 1 prompts contain only `+` with numbers ≤ 20.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit: `feat: class-scaled Sums generator`.

### Task 4: Games catalog, question bank, seed script, GET /questions

**Files:**
- Create: `lib/games.ts`, `lib/questions.ts`, `scripts/seed.ts`, `content/` (folder; Task 7 fills it), `content/sample.json` (6 items, one per kind, for tests), `app/api/v1/questions/route.ts`
- Test: `test/questions.test.ts`

**Interfaces:**
- Consumes: `genSums`, `Question`, `requireStudent`.
- Produces:
  - `GAMES: Record<GameId, { id: GameId; name: string; subject: Subject; kind: Question['kind']; source: 'gen' | 'bank' }>` with ids `'sums' | 'fill-gap' | 'true-false' | 'gk-rush' | 'spell-it'` (names "Sums", "Fill the Gap", "True or False", "GK Rush", "Spell It")
  - Bank document: `{ _id: string (stable slug), game: GameId, subject, strand, topic, gradeMin, gradeMax, kind, prompt, options?, answer, explanation?, difficulty: 1|2|3, status: 'ok'|'review' }`
  - `pickQuestions(db, game: GameId, grade: number, n: number, studentId: ObjectId): Promise<Question[]>`: returns only `status:'ok'` items with `gradeMin ≤ grade ≤ gradeMax`, excluding ids answered in the student's last 3 runs of that game (falls back to allowing repeats when fewer than `n` remain), shuffled.
  - `GET /api/v1/questions?game=<id>&n=<1..30, default 20>` → `{ game, grade, questions: Question[] }`. Unknown game → 400 `bad_game`.
  - `npm run seed` (`tsx scripts/seed.ts`): upserts every `content/*.json` (array of bank docs) by `_id` and prints counts per game and grade band.

- [ ] **Step 1: Write failing tests** (seed `content/sample.json` in `beforeEach`):
  - `game=sums` for a grade-3 student → 20 `tf` items
  - `game=fill-gap` returns only items whose grade range covers the student's class
  - after `PATCH /me {grade:9}`, the next call returns grade-9 items **(Review Focus 3)**
  - `status:'review'` items never appear
  - `game=nope` → 400 `bad_game`
  - with no token → 401
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement (add dev dep `tsx`). **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit: `feat: games catalog, question bank sampling, seed script`.

### Task 5: Runs, coins, bests, streak, mastery, GET /progress

**Files:**
- Create: `lib/progress.ts`, `app/api/v1/runs/route.ts`, `app/api/v1/progress/route.ts`
- Test: `test/runs.test.ts`

**Interfaces:**
- Produces:
  - `coinsFor(correct: number, total: number, newBest: boolean): number` (formula in Global Constraints)
  - `nextStreak(prev: {day, count}, now: Date): {day, count}`: IST day `YYYY-MM-DD`; same day keeps the count, the next day adds 1, anything else resets to 1
  - `POST /api/v1/runs {runId: string, game, score, correct, total, durationMs, answers: [{q: string, topic: string, ok: boolean}]}` → `{coinsEarned, coins, best, newBest, streak}`. Saves the run, updates `bests[game]`, `coins`, `streak` and `mastery[topic]` (`c` += ok, `t` += 1).
  - `GET /api/v1/progress` → `{ coins, streak, bests, mastery, recent: [{day, runs, correct}] (last 7 IST days) }`

- [ ] **Step 1: Write failing tests:**
  - `coinsFor(8,10,false) === 13`, `coinsFor(7,10,true) === 12`, `coinsFor(0,0,false) === 0`
  - `nextStreak({day:'2026-11-22',count:3}, new Date('2026-11-23T10:00:00+05:30'))` → `{day:'2026-11-23',count:4}`; same day → unchanged; a gap → count 1; 23:30 UTC on the 22nd counts as the 23rd in IST
  - posting a run updates `bests`, `coins` and `mastery`
  - **posting the same `runId` twice returns the first result and does not add coins again (Review Focus 1)**
  - `correct > total`, negative numbers, unknown game, or `answers.length > 50` → 400 `bad_run`
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement (duplicate runId: catch the duplicate-key error and return the stored result). **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit: `feat: runs with idempotent coins, bests, IST streak, mastery, progress`.

### Task 6: Email codes: verify progress and log in on a new device

**Files:**
- Create: `lib/mailer.ts`, `lib/ratelimit.ts`, `app/api/v1/auth/code/route.ts`, `app/api/v1/auth/verify/route.ts`
- Test: `test/auth.test.ts`

**Interfaces:**
- Produces:
  - `sendCode(email: string, code: string): Promise<void>`: nodemailer via `SMTP_URL`, otherwise `console.log('[code]', email, code)`. Subject "Your LevelUp code: <code>". The body says it's from LevelUp by Find My Tutor and that the code expires in 10 minutes.
  - `limit(key: string, max: number, windowMs: number): boolean` (in-memory sliding window)
  - `POST /auth/code {email, purpose: 'verify'|'login'}`. `verify` requires a bearer token; `login` requires the email to belong to a verified student, otherwise 404 `no_account`. Limit 5 per 10 minutes per IP and per email, then 429 `slow_down`. → `{sent: true}`.
  - `POST /auth/verify {email, code, purpose}`. `verify`: sets `email`, `emailVerified: true` and `consent: true` on the token's student → `{student}`. `login`: issues a new token for the email's student → `{token, student}`. A wrong code → 400 `bad_code`; more than 5 attempts or expired → 400 `code_expired`.
- [ ] **Step 1: Write failing tests:** stub `sendCode` with `vi.mock` to capture the code. Cover:
  - the verify flow sets `emailVerified`
  - the login flow returns a new working token
  - a wrong code 5 times → `code_expired`
  - the 6th request in a window → 429
  - **verifying an email already verified by another student → 409 `email_in_use` (Review Focus 5)**
  - logging in with an unknown email → 404 `no_account`
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement (codes stored as SHA-256 with `attempts`). **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit: `feat: email codes for verifying progress and logging in`.

### Task 7: Slice question bank + AI second-pass check + tutor review CSV

**Files:**
- Create: `content/fill-gap.json`, `content/true-false.json`, `content/gk-rush.json`, `content/spell-it.json`, `scripts/check-content.ts`, `scripts/export-review.ts`
- Test: `test/content.test.ts`

**Interfaces:**
- Consumes: the bank document shape from Task 4.
- Produces: at least 30 `status:'ok'` items per game per band, for bands 1–2, 3–5, 6–8, 9 and 10 (≈ 600 items). Science `true-false` for classes 9–10 is split across strands `physics`, `chemistry` and `biology` (at least 10 each per class). `spell-it` items: kind `spell`; prompt is a kid-friendly clue sentence, answer a single lowercase word of 3–12 letters for that class band. `mcq` items have exactly 4 unique options, the answer is one of them, and every item has a one-line `explanation`. Content follows the NCERT syllabus for the class.
- `npm run check:content`: schema check (the same rules as the test) and prints counts.
- `npm run export:review`: writes `review/levelup-questions.csv` (id, game, class range, prompt, options, answer, explanation, status) for the FMT tutor.

- [ ] **Step 1: Write the failing test** `test/content.test.ts`: loads every `content/*.json`; asserts the schema rules above, that ids are unique, the per-game per-band minimums, no answer that is just "all of the above" / "none of the above", and that `tf` answers are `'true'`/`'false'`.
- [ ] **Step 2:** Run → FAIL (files missing).
- [ ] **Step 3:** Write the content (content agents, one per game). Then run an **independent second pass**: a fresh agent re-answers every item without seeing the key. Items where it disagrees, or that it flags as ambiguous, are fixed or set to `status:'review'`.
- [ ] **Step 4:** Run `npm test` → PASS; `npm run check:content` prints counts; `npm run export:review` writes the CSV.
- [ ] **Step 5:** Commit: `content: slice question bank (Fill the Gap, True or False, GK Rush, Spell It) + review export`.

## Part B — Android app (levelup-app, this repo)

### Task 8: API client with cache and offline run queue

**Files:**
- Create: `lib/api.dart`, `lib/learn/question.dart`
- Modify: `pubspec.yaml` (add `http`), `lib/store.dart` (token, profile JSON, question cache, run queue)
- Test: `test/api_test.dart`

**Interfaces:**
- Produces:
  - `class Question { String id, kind, prompt, answer, topic; List<String>? options; String? explanation; factory Question.fromJson(Map) }`
  - `class Profile { String id, name; int grade, coins, face; bool emailVerified; String? email; List<int> faces; int streak; Map<String,int> bests; factory Profile.fromJson(Map) }`
  - `class Api { Api({http.Client? client, String base = const String.fromEnvironment('API_BASE', defaultValue: 'https://levelup.findmytutorindia.com')}); static late Api i; }` with methods:
    - `Future<Profile> createStudent(String name, int grade, {String? email, bool consent = false})`
    - `Future<Profile> me()`
    - `Future<Profile> update({String? name, int? grade, int? face})`
    - `Future<List<Question>> questions(String game)`
    - `Future<RunResult> submitRun(RunSubmit run)`
    - `Future<void> flushQueue()`
    - `Future<void> sendCode(String email, String purpose)`
    - `Future<Profile> verify(String email, String code, String purpose)`
  - `class ApiError implements Exception { int status; String code; }`. A 401 calls `Store.signOut()` and throws `ApiError(401,'unauthorized')`.
  - `Store` additions:
    - `token` getter and setter, `profile` (`Profile?`, persisted as JSON), `signOut()`
    - `cachedQuestions(String game, int grade)`
    - `queueRun(Map)`, `takeQueue()`
- Behaviour:
  - `questions()` fetches when online and stores in the cache keyed `q_<game>_<grade>`. On a network error it returns the cached list, or throws `ApiError(0,'offline')` if there is none.
  - `submitRun` sends at once. On a network error it queues and returns a local `RunResult` using the same coins formula. `flushQueue` posts queued runs (each keeps its `runId`).

- [ ] **Step 1: Write failing tests** with `package:http/testing` `MockClient` and `SharedPreferences.setMockInitialValues({})`:
  - `createStudent` stores the token and profile
  - `questions('sums')` hits `/api/v1/questions?game=sums&n=20` with the bearer header
  - offline (the client throws) → returns the cached list
  - **a cache for grade 4 is not used after the profile grade changes to 7 (Review Focus 3)**
  - **a 401 clears the token and profile (Review Focus 2)**
  - an offline `submitRun` is queued and `flushQueue` posts it with the same `runId`
  - local coins `coinsFor(8,10,false) == 13`
- [ ] **Step 2:** `flutter test test/api_test.dart` → FAIL. **Step 3:** Implement. **Step 4:** → PASS.
- [ ] **Step 5:** Commit: `feat(app): API client with question cache and offline run queue`.

### Task 9: Onboarding with Pixi, and LevelUp identity

**Files:**
- Create: `lib/onboarding.dart`
- Modify: `lib/main.dart` (route to onboarding when `Store.token == null`; init `Api.i`), `android/app/build.gradle.kts` (`applicationId = "in.findmytutorindia.levelup"`), `android/app/src/main/AndroidManifest.xml` (`android:label="LevelUp"`), `lib/store.dart`
- Test: `test/onboarding_test.dart`

**Interfaces:**
- Consumes: `Api.createStudent`, `Profile`, `PixelArt`, `face()`, `PixelButton`, `pixelText`, `Sfx`.
- Produces: `class Onboarding extends StatefulWidget { final VoidCallback onDone; }`. Steps:
  1. **Greeting:** Pixi (`face('up','grin')`, 120 px, build-in) types (40 ms per character, `tick` sound) "Hi there! I'm Pixi.\nLet's play games and get super smart together!" → button "LET'S GO"
  2. **Name:** "What should I call you?", text field, max 20 characters, validated as on the server
  3. **Class:** "Which class are you in?" — a 5×2 grid of pixel tiles 1–10
  4. **Grown-up email:** "Ask a grown-up to add their email so your progress is never lost." Email field, consent checkbox ("I'm the parent/guardian and I agree to LevelUp saving my child's name, class and game progress."), buttons "SAVE" and "SKIP FOR NOW". If an email is typed, the checkbox is required.
  5. **Create:** calls `createStudent`. A network failure shows "Oops, no internet! Connect once to set up, then you can play offline." with "TRY AGAIN" **(no crash)**.
  6. **Done:** Pixi grins and says "Awesome, <name>! Let's level up!" → `onDone`.
  - Steps change with the existing `PixelRoute`-style pixel wipe. Back arrow on steps 2–4.
- [ ] **Step 1: Write failing widget tests:**
  - LET'S GO → the name step appears
  - empty name disables NEXT
  - choosing class 5 then SKIP calls `createStudent('Aarav', 5)` (fake `Api`)
  - an email without consent keeps SAVE disabled
  - when `createStudent` throws, "TRY AGAIN" is shown
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `flutter analyze` clean.
- [ ] **Step 5:** Commit: `feat(app): Pixi onboarding (name, class, grown-up email) and LevelUp identity`.

### Task 10: Learning engines Sprint, Pick, Spell + run submission from the shell

**Files:**
- Create: `lib/learn/sprint.dart`, `lib/learn/pick.dart`, `lib/learn/spell.dart`, `lib/learn/catalog.dart`
- Modify: `lib/kit.dart` (`GameCtl.answer`, learning-run submission in `_gameOver`), `lib/games.dart` (the list becomes the 5 learning games)
- Delete: `lib/games/*.dart` (arcade games) and `test/merge_test.dart`. Keep the useful parts of `lib/games/sums.dart` (layout, card spring, timer bar) inside `sprint.dart`.
- Test: `test/learn_test.dart`

**Interfaces:**
- Consumes: `Api.questions`, `Api.submitRun`, `Question`, `GameShell`, `LoopState`, `PixelStage`, `Spring`, `approach`.
- Produces:
  - `GameCtl` gains `final List<Map> answers`, `int correct`, `int total`, and `void answer(Question q, bool ok)`. `ok` → `add(1 + streakBonus)` + `bump()`. A miss → `hit()` + `popText` showing the right answer, and the explanation shown for 1.4 s.
  - `GameInfo` gains `final bool learn` and `final String subject`. For learning games, `_gameOver` builds a `RunSubmit(runId: uuid-v4 from Random.secure, game, score, correct, total, durationMs, answers)`, calls `Api.i.submitRun`, and shows the server's `coinsEarned`.
  - `class LearnGame extends GameWidget`: loads `Api.i.questions(id)` in `initState`. While loading, Pixi shows "Loading questions…". On `ApiError(0,'offline')` with no cache: "Connect to the internet once to download questions" and `ctl.end()` with no score.
  - Engines (each `extends LoopState`):
    - `SprintGame(ctl, questions)`: the Sums mechanic. The prompt card springs in; RIGHT (blue) / WRONG (orange) halves; timer 6 s, falling to 2.5 s over 20 questions; the run ends on a miss or timeout, or after 20 questions.
    - `PickGame(ctl, questions)`: prompt card plus 4 option tiles in a 2×2 grid with spring pop; 10 s timer, falling to 5 s; 3 hearts (a miss loses one); ends with no hearts or after 20 questions.
    - `SpellGame(ctl, questions)`: clue on top; letter tiles = the answer's letters + 3 random distractors, shuffled; tap tiles to fill the slots, tap a filled slot to return its letter; a complete correct word scores; a wrong full word wobbles and counts as a miss; 3 hearts; 20 s per word.
  - `catalog.dart`: the 5 `GameInfo`s with `learn: true` (ids and names as in Task 4), the right engine, a 16×16 icon (Sums keeps `sumsIcon`; new icons for the others: book-with-blank, flask with T/F, globe, letter blocks), and how-to-play `rules`.
- [ ] **Step 1: Write failing tests** (pump engines with fixed question lists and a fake `Api`):
  - Sprint: tapping RIGHT on a true item → `ctl.correct == 1`; WRONG on a true item → `ctl.over`
  - Pick: tapping the correct option scores; 3 misses → over
  - Spell: tapping the letters of `cat` in order scores; `tac` counts as a miss
  - at game over, `submitRun` receives `correct`, `total` and an `answers` list with topics
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `flutter analyze` clean.
- [ ] **Step 5:** Commit: `feat(app): Sprint/Pick/Spell learning engines; 5 slice games replace arcade games`.

### Task 11: Home by subject, save-progress flow, profile sync

**Files:**
- Modify: `lib/main.dart` (Home), `lib/store.dart`
- Create: `lib/save_progress.dart`
- Test: `test/home_test.dart`

**Interfaces:**
- Consumes: `Api.me`, `Api.flushQueue`, `Api.sendCode`, `Api.verify`, `Api.update`, catalog.
- Produces:
  - On launch: `Api.me()` → updates `Store.coins` and `Store.profile`, then `flushQueue()` (both silent when offline).
  - Header: "Hi, <name>!" plus "CLASS <n>" pill (tap → class picker → `Api.update(grade:)`). Coins come from the profile.
  - Banner shown while `!emailVerified`: "Save your progress ✦" → `SaveProgress` page.
  - Sections "MATHS", "ENGLISH", "SCIENCE" and "GK" with the 5 game tiles.
  - The faces shop, chest and toggles stay.
  - `SaveProgress`:
    - email + consent → `sendCode(email,'verify')`
    - a 6-digit code field → `verify(...)` → success burst + "Progress saved!"
    - a `409 email_in_use` shows "This email already has a LevelUp account" with "LOG IN INSTEAD", which runs the same flow with purpose `login` and replaces the token
  - Also a "Already playing on another device? Log in" link on the onboarding greeting (same login flow).
- [ ] **Step 1: Write failing widget tests:**
  - an unverified profile shows the banner, a verified one hides it
  - tapping the class pill and choosing 8 calls `update(grade: 8)`
  - a 409 on verify shows LOG IN INSTEAD
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `flutter analyze` clean.
- [ ] **Step 5:** Build a release APK pointed at the local API (`--dart-define=API_BASE=http://<pc-lan-ip>:3000`), install it on the phone, and play all 5 games end to end. Check that runs appear in Mongo.
- [ ] **Step 6:** Commit: `feat(app): subject home, class switch, save-progress and login by code`.

## Part C — Web (levelup-web)

### Task 12: Design system: tokens, fonts, pixel sprites, core components

**Files:**
- Modify: `app/globals.css` (`@theme` tokens from Global Constraints), `app/layout.tsx` (`next/font/google` Bricolage Grotesque as `--font-ui`, Doto as `--font-dots`)
- Create: `lib/sprites.ts`, `components/pixel/Pixel.tsx`, `components/pixel/Pixi.tsx`, `components/ui/Button.tsx`, `components/ui/Card.tsx`, `lib/useSpring.ts`
- Test: `test/sprites.test.ts`

**Interfaces:**
- Produces:
  - `type Sprite = { w: number; h: number; frames: [number, number, 'o'|'k'|'w'|'b'][][] }`
  - `art(frames: string[][]): Sprite` (same ASCII format as the app)
  - `face(eye, mouth): Sprite` (same 36 moods as `lib/pixel.dart`)
  - `ICONS: Record<GameId, Sprite>`
  - `<Pixel sprite fps? size? build? />`: SVG `<rect>`s, `shape-rendering="crispEdges"`, pixel build-in on mount (12 ms stagger, `back.out(3)` via CSS transitions), frame playback
  - `<Pixi mood? says? />`: face + speech bubble with typed text
  - `<Button variant="orange"|"navy"|"ghost">` pill
  - `<Card>` rounded-2xl with border `#e2e8f0`
  - `useSpring(target, {k=420, d=26})`: rAF spring value
  - Reduced motion: build-in and loops off under `prefers-reduced-motion`.
- [ ] **Step 1: Write failing tests:** `art()` parses 2 frames of 16×16; `face('wink','grin')` matches the app's pixel set (copy the coordinate list from `lib/pixel.dart` into the test); every `ICONS` entry is 16×16.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `npm run build` OK.
- [ ] **Step 5:** Commit: `feat(web): FMT x pixel design system`.

### Task 13: Landing, onboarding /start, hub /play, client auth

**Files:**
- Create: `lib/client.ts`, `app/page.tsx` (replace placeholder), `app/start/page.tsx`, `app/play/page.tsx`, `app/privacy/page.tsx`
- Test: `test/client.test.ts`

**Interfaces:**
- Consumes: the API routes; design components.
- Produces:
  - `api<T>(path: string, init?): Promise<T>`: adds the bearer from `localStorage['lu_token']`; on 401 removes the token and redirects to `/start` **(Review Focus 2)**; throws `{status, code}`
  - `useStudent(): { student, loading, refresh }`
  - Landing:
    - Hero: Pixi + "Learn. Play. LevelUp." + "Fun learning games for classes 1–10 — Maths, English, Science & GK." + "Start playing" (→ `/start`, or `/play` when there's a token)
    - Subject cards and a 3-step "how it works"
    - FMT block: "Need a tutor? Find My Tutor offers a free first class →" linking to https://findmytutorindia.com
    - Footer "LevelUp is by Find My Tutor"
  - `/start`: the same 4 steps and copy as the app's onboarding (Task 9), FMT light style
  - `/play`: "Hi, <name>! · Class <n>" (class switch), coins in Doto, streak, save-progress banner, game cards grouped by subject
  - `/privacy`: plain privacy text: what is stored (first name, class, grown-up email, game progress), why, how to delete (email support), no ads, no tracking
- [ ] **Step 1: Write failing tests** for `api()` (mock `fetch` and `localStorage`): adds the bearer header; a 401 clears the token and calls the redirect hook; a 400 body's `code` comes through on the error.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `npm run build` OK; manually: `/start` creates a student, `/play` lists the 5 games.
- [ ] **Step 5:** Commit: `feat(web): landing, onboarding, game hub, client auth`.

### Task 14: Web engines Sprint, Pick, Spell + /play/[game]

**Files:**
- Create: `components/games/Sprint.tsx`, `components/games/Pick.tsx`, `components/games/Spell.tsx`, `components/games/GameFrame.tsx`, `app/play/[game]/page.tsx`, `lib/run.ts`
- Test: `test/engines.test.ts` (pure logic)

**Interfaces:**
- Consumes: `api`, `GAMES`, `Question`, `coinsFor`, design components.
- Produces:
  - `createRun(questions)`: a reducer-style state with `answer(id, ok)`, `streakBonus()`, `toSubmit(runId, game, durationMs)`. The rules match the app engines (timers, hearts, 20-question cap, streak bonus).
  - `GameFrame`: how-to-play card → countdown → engine → results card (score in Doto, `coinsEarned`, best, "Play again" / "All games", FMT CTA on the results card). Posts the run with `crypto.randomUUID()` as `runId`.
  - Engines are DOM + Tailwind with `useSpring` animations, a dot-matrix backdrop, and keyboard support:
    - Sprint: `←`/`→` for WRONG/RIGHT
    - Pick: `1`–`4`
    - Spell: type letters, `Backspace` to undo
- [ ] **Step 1: Write failing tests** for `createRun`: the streak bonus grows +1 every 3 in a row and resets on a miss; Pick ends after 3 misses; Sprint ends on the first miss; `toSubmit` includes topics.
- [ ] **Step 2:** → FAIL. **Step 3:** Implement. **Step 4:** → PASS; `npm run build` OK; manually play all 5 games in the browser at phone and desktop widths.
- [ ] **Step 5:** Commit: `feat(web): Sprint/Pick/Spell engines and game pages`.

### Task 15: /progress, /save, /login + deploy notes

**Files:**
- Create: `app/progress/page.tsx`, `app/save/page.tsx`, `app/login/page.tsx`, `docs/deploy.md`
- Modify: `README.md`

**Interfaces:**
- Consumes: `/progress`, `/auth/code`, `/auth/verify`, `api`.
- Produces:
  - `/progress`: coins, streak, bests per game, a mastery bar per topic (green ≥ 80%, orange < 50%), last 7 days as a dot-matrix bar chart
  - `/save`: the same flow and copy as the app's SaveProgress (Task 11), including 409 → "Log in instead"
  - `/login`: email → code → stores the new token → `/play`
  - `docs/deploy.md`:
    - Vercel project with env vars `MONGODB_URI`, `SMTP_URL`, `MAIL_FROM`
    - `npm run seed` against Atlas
    - DNS `CNAME levelup → cname.vercel-dns.com`
    - building the APK with `--dart-define=API_BASE=https://levelup.findmytutorindia.com`
- [ ] **Step 1:** Implement the pages (their logic is covered by Task 6 API tests and Task 13 client tests).
- [ ] **Step 2:** `npm test` all PASS; `npm run build` OK; manually: verify flow with the code from the console log, log in from a private window with the same email, and see the same progress.
- [ ] **Step 3:** Commit: `feat(web): progress, save and login pages; deploy guide`.

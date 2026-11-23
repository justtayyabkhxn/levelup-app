# LevelUp phase 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Seven game types in every subject, chosen with subject and topic dropdowns; weekly and monthly leaderboards for verified students; five new music tracks; a Settings screen with volume and mute; and all of it on the web, re-skinned in the FindMyTutor design language mixed with pixel art.

**Architecture:** The server adapts the existing question bank and new per-topic Maths generators into per-type "rounds" (`/catalog`, `/rounds`), so both clients only render rounds. The leaderboard is a Mongo aggregation over `runs` per IST period, filtered to verified students in the caller's class. The app adds a Play screen, four new engines on the existing kit, Settings and Leaderboard. The web is rebuilt on the FMT design system with framer-motion and gains the same engines, picker, leaderboard, settings and Web Audio.

**Tech Stack:** As in phase 1 (Next.js 16, Tailwind 4, MongoDB 7 driver, Vitest, Flutter 3.47, flutter_soloud), plus `framer-motion` on the web.

**Spec:** `docs/superpowers/specs/2026-11-23-levelup-phase2-design.md` (phase 1 spec: `2026-11-23-levelup-design.md`).

## Global Constraints

- Repos: web `C:\other-projects\levelup-web`, app `C:\other-projects\pixel-games`. Work on branch `levelup-phase2` in each. Commit as configured and never push. Every git command runs with `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'`.
- Subjects: `maths | english | science | gk`. Types: `sprint | quiz | pop | match | sort | order | spell`. Run `game` id = `<subject>:<type>`. The legacy ids `sums | fill-gap | true-false | gk-rush | spell-it` stay accepted.
- A type is offered for a subject, topic and grade only if at least **8** rounds can be built.
- Leaderboard: periods `week` (Monday 00:00 to Sunday 23:59:59 IST) and `month` (calendar month, IST). Only `emailVerified` students in the caller's grade are listed. Top 50 plus the caller's own rank. Points = sum of run `score`. Ties go to the earlier time of reaching the points. A public row exposes only `{name, face, grade, points, rank}`.
- Weekly rewards for the previous week's ranks: 1st 50, 2nd 30, 3rd 20, 4th–10th 10 coins. Granted once per student per week.
- Match pairs: answers ≤ 18 characters and unique within a round. Sort: exactly 2 buckets. Order: 3–7 items. Spell: answers `/^[a-z]{3,12}$/`.
- Settings keys (app shared_preferences and web localStorage): `soundOn` (bool, default true), `musicVol` (0–1, default 0.6), `sfxVol` (0–1, default 0.8), plus `haptics` (app only). Master off silences everything immediately, including music that is already playing.
- Music tracks: `home`, `game`, `maths`, `english`, `science`, `gk`, `results`. The web uses mono 22050 Hz copies in `public/audio/`.
- Web design tokens (Tailwind 4 `@theme`):

  | Token | Value |
  |---|---|
  | brand | `#4ea1a7` (dark `#3a8a90`, light `#6dbdc3`) |
  | orange | `#fc5b39` (dark `#e04a28`, light `#fd7a5e`) |
  | yellow | `#fedd5e` (dark `#f5cc2e`) |
  | navy | `#024bad` (dark `#013a8a`, light `#0a5fd4`) |
  | red | `#fe3131` |
  | surface | `#f8fafc` |
  | surface-alt | `#eef6f7` |
  | card | `#ffffff` |
  | heading | `#0a1628` |
  | body | `#374151` |
  | muted | `#6b7280` |
  | subtle | `#94a3b8` |
  | border | `#e2e8f0` |
  | border-dark | `#cbd5e1` |

  - Fonts: Bricolage Grotesque 300–800 (UI); Doto (scores, points, timers).
  - Buttons: `rounded-xl min-h-[44px]`. Cards: `rounded-2xl border shadow-md`. Container: `max-w-7xl mx-auto px-4 sm:px-6 lg:px-8`. Sections: `py-24`.
  - Roles: orange is the CTA; teal is the active nav state; navy is the hero/footer; yellow is for crowns and ratings only.
  - Pixel sprites replace icon libraries.
- The app keeps its dark pixel arcade look. Pixel art stays small and crisp.
- New dependencies: `framer-motion` (web) only.

## Review Focus

1. **A topic too thin for a type:** `/catalog` marks it unavailable, `/rounds` returns 404 `not_enough`, and neither client shows an empty or broken game. Tests in Task 2, Task 7 and Task 14.
2. **Leaderboard privacy and isolation:** an unverified student, or one in another class, never appears; rows carry only the public fields; the week flips at Monday 00:00 IST. Test in Task 3.
3. **Ambiguous Match round:** two prompts sharing the same answer must never appear in one round. Test in Task 2.
4. **Master sound off:** music already playing stops at once, and the setting survives an app or page restart. Tests in Task 5 and Task 13.
5. **Legacy game ids:** an old app version posting `game: "sums"` still saves the run and best. Test in Task 2.

---

## Part A — API (levelup-web)

### Task 1: Maths topic generators

**Files:**
- Create: `lib/maths-topics.ts`
- Test: `test/maths-topics.test.ts`

**Interfaces:**
- Produces:
  - `MATHS_TOPICS: {id, name, gradeMin, gradeMax}[]` with ids `addition, subtraction, multiplication, division, fractions, decimals, integers, equations, exponents, algebra, trig, quadratics`
  - `type Fact = {prompt: string; answer: string; wrongs: string[]; value?: number; topic: string}`
  - `genFacts(topic: string, grade: number, n: number, rand?): Fact[]`, where `prompt` is an expression (e.g. `"3/4 + 1/4"`), `answer` its exact value and `wrongs` 3 unique plausible wrong values
  - `genNumberSets(grade, n, rand)` for Order: 4–5 numbers (or fractions/decimals by grade) plus the sorted answer
  - `genSortCards(grade, n, rand)` for Sort: buckets and cards (even/odd for grades 1–3, > or < a pivot for 4–6, prime/composite for 7–10)
  - Reuse the exact-rational and formatting helpers in `lib/maths.ts` (refactor shared bits out; `genSums` behaviour unchanged).
- [ ] **Step 1: Failing tests:**
  - every topic yields facts only within its grade range (out of range throws `bad_topic`)
  - `answer` is exact (checked by an evaluator on the prompt)
  - `wrongs` never equal `answer` and are unique
  - number sets are sorted correctly
  - sort cards are classified correctly
  - all existing `test/maths.test.ts` still pass
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** `npm test` → PASS.
- [ ] **Step 5:** Commit `feat: per-topic maths generators`.

### Task 2: Round adapters, /catalog, /rounds, run ids

**Files:**
- Create: `lib/rounds.ts`, `lib/catalog.ts`, `app/api/v1/catalog/route.ts`, `app/api/v1/rounds/route.ts`
- Modify: `lib/games.ts` (types plus legacy map), `app/api/v1/runs/route.ts` (accept `subject:type`)
- Test: `test/rounds.test.ts`

**Interfaces:**
- Consumes: `genFacts`, `genNumberSets`, `genSortCards`, the bank (`status: 'ok'`, grade range).
- Produces:
  - Round types:
    - `SprintRound {prompt, truth: boolean}`
    - `QuizRound` and `PopRound {prompt, options[4], answer}`
    - `MatchRound {pairs: {left, right}[4]}`
    - `SortRound {buckets: [string, string], cards: {text, bucket: 0|1}[] (6)}`
    - `OrderRound {prompt, items: string[], answer: string[]}`
    - `SpellRound {clue, answer}`
    - every round also carries `qs: {q, topic}[]` (source ids for mastery)
  - `buildRounds(subject, topic | 'all', type, grade, n, rand?): Round[] | null`, which returns null when fewer than 8 rounds can be built. Sources follow the spec's table:
    - tf → Sprint and Sort (TRUE/FALSE)
    - mcq → Quiz, Pop, Match (short answers) and Sprint (a correct or wrong candidate)
    - fill-gap mcq with its answer filled in → Order (words)
    - spell items, plus one-word GK/Science answers → Spell
    - Maths uses the generators for every type
  - `GET /api/v1/catalog?subject=` → `{subject, grade, topics: [{id, name, count}], types: [{type, available}]}`. Topic names: Maths from `MATHS_TOPICS`; others a title-cased bank topic.
  - `GET /api/v1/rounds?subject=&topic=all|<id>&type=&n=1..30 (default 20)` → `{subject, topic, type, rounds}`. Errors: 404 `not_enough`; 400 `bad_subject` / `bad_type` / `bad_topic`.
  - `POST /runs` accepts `game` as `subject:type` or a legacy id; bests keyed by game; an unknown id → 400 `bad_run`.
- [ ] **Step 1: Failing tests:**
  - each type's round shape is valid
  - Match answers are unique within a round and ≤ 18 characters **(Review Focus 3)**
  - Sort has 2 buckets and 6 cards
  - Order answer = sorted/original order and `items` is a permutation that differs from `answer`
  - a thin topic → catalog `available: false` and rounds 404 `not_enough` **(Review Focus 1)**
  - catalog topics only cover the caller's grade
  - posting `game: "sums"` and `"maths:pop"` both save the run and best **(Review Focus 5)**
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** `npm test` → PASS.
- [ ] **Step 5:** Commit `feat: per-type rounds, catalog and subject:type runs`.

### Task 3: Leaderboard and weekly rewards

**Files:**
- Create: `lib/leaderboard.ts`, `app/api/v1/leaderboard/route.ts`, `app/api/v1/me/rewards/route.ts`
- Modify: `lib/db.ts` (index `runs {createdAt: 1, studentId: 1}`), `lib/auth.ts` publicStudent (adds `rewards: {lastWeek}`)
- Test: `test/leaderboard.test.ts`

**Interfaces:**
- Produces:
  - `periodRange(period: 'week'|'month', now: Date): {start: Date, end: Date, key: string}` in IST (key: `2026-W48` / `2026-11`)
  - `GET /api/v1/leaderboard?period=week|month` → `{period, key, endsAt, rows: [{rank, name, face, grade, points}], me: {rank|null, points, verified}}`. Aggregate runs in range → sum score, plus the earliest time reaching the total → join students `{emailVerified: true, grade: caller.grade}` → sort points desc, then reachedAt asc → top 50. 60 s in-memory cache per `(period key, grade)`.
  - `POST /api/v1/me/rewards` → claims last week's prize if not already claimed → `{won, coins, rank}`; idempotent (stored key `rewards.lastWeek`).
- [ ] **Step 1: Failing tests:**
  - an unverified student with the top score is absent; another grade is absent; rows have exactly the public keys **(Review Focus 2)**
  - `periodRange` at Sunday 23:59 IST vs Monday 00:00 IST gives different keys
  - tie-break by earlier reach
  - `me.rank` for a student ranked 60th
  - a reward is claimed once (a second claim returns `won: 0`), with amounts per the Global Constraints
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** `npm test` → PASS.
- [ ] **Step 5:** Commit `feat: weekly/monthly class leaderboards and weekly rewards`.

## Part B — Sound

### Task 4: Five new music tracks and web audio copies

**Files:**
- Modify: `C:\other-projects\pixel-games\tool\gen_sounds.dart`, `pubspec.yaml` (if assets need listing)
- Create (generated): app `assets/music/{maths,english,science,gk,results}.wav`; web `public/audio/*.wav` (all music and sfx as mono 22050 Hz copies)

**Interfaces:**
- Produces:
  - Track files with these names. Each is a seamless loop of 16–24 bars with an A/B structure, a counter-melody in its B section and a drum fill every 8 bars.
  - **maths:** 112 BPM, D minor funk, syncopated bass, claps on 2 and 4.
  - **english:** 120 BPM, F major, bouncy, whistle-like sine lead with vibrato.
  - **science:** 90 BPM, E minor, spacey 16th arps with echo, slow pad.
  - **gk:** 104 BPM, G major adventure march, toms and snare rolls.
  - **results:** 128 BPM, C major, triumphant, 8 bars.
  - Peak levels ≤ 0.8 and loudness similar to the existing tracks.
  - `dart run tool/gen_sounds.dart --web C:/other-projects/levelup-web/public/audio` writes the web copies.
- [ ] **Step 1:** Implement the compositions and the `--web` option.
- [ ] **Step 2:** Run the generator. Check every file exists and has a peak ≤ 0.8 and a non-silent RMS (print them from the script), and that loops are sample-continuous at the wrap point (max |x[0] − x[last]| small).
- [ ] **Step 3:** Commit in both repos (`feat: five new music tracks` / `assets: web audio copies`).

## Part C — Android app (pixel-games)

### Task 5: Settings screen and per-channel volume

**Files:**
- Create: `lib/settings.dart`
- Modify: `lib/sound.dart`, `lib/store.dart`, `lib/main.dart` (gear button on Home; remove the old bottom toggles)
- Test: `test/settings_test.dart`

**Interfaces:**
- Produces:
  - `Store.soundOn`, `Store.musicVol`, `Store.sfxVol` (keys per the Global Constraints; migrate the old `sound`/`music` bools on first read)
  - `Sfx.play` scales by `sfxVol` × soundOn
  - `Sfx.setMusicVolume(v)` applies live
  - `Sfx.music(track)` accepts the 7 track names and is silent when `!soundOn`
  - `Sfx.applySettings()` re-applies everything immediately
- Settings screen: pixel-styled sliders (10 steps) for MUSIC and SOUNDS, a SOUND master switch, HAPTICS, an "About LevelUp by Find My Tutor" line, and a version string.
- [ ] **Step 1: Failing tests:**
  - toggling master off calls a fake audio backend to stop or mute the current music **(Review Focus 4)**
  - values persist across a new `Store.init()`
  - the old `sound: false` migrates to `soundOn: false`
- [ ] **Step 2:** → FAIL. **Step 3:** Implement (put a small `AudioBackend` seam in `Sfx` for tests). **Step 4:** `flutter test` and `flutter analyze` → PASS.
- [ ] **Step 5:** Commit `feat(app): settings screen with music/sfx volume and master switch`.

### Task 6: App data layer for catalog and rounds

**Files:**
- Create: `lib/learn/rounds.dart` (Round models from the Task 2 shapes)
- Modify: `lib/api.dart` (`catalog(subject)`, `rounds(subject, topic, type)` with cache key `r_<subject>_<topic>_<type>_<grade>`), `lib/store.dart` (last pick)
- Test: `test/rounds_test.dart`

**Interfaces:**
- Produces:
  - `Catalog {topics: [{id, name, count}], types: [{type, available}]}`
  - `Api.catalog(String subject)` (cached, offline fallback)
  - `Api.rounds(...) → List<Round>`, with a 404 `not_enough` → `ApiError(404, 'not_enough')`
  - Round classes: `SprintRound`, `QuizRound`, `PopRound`, `MatchRound`, `SortRound`, `OrderRound`, `SpellRound`, each with `qs`
- [ ] **Step 1: Failing tests:** JSON parsing for every round type; cache keyed by grade; `not_enough` mapped. **Step 2–4:** implement, then `flutter test` passes.
- [ ] **Step 5:** Commit `feat(app): catalog and rounds API`.

### Task 7: Play screen (dropdowns + type grid) on round-based Sprint, Quiz and Spell

**Files:**
- Create: `lib/learn/play_screen.dart`, `lib/learn/types.dart` (7 type infos: name, icon 16×16, how-to-play rules, engine builder)
- Modify: `lib/main.dart` (Home: Play button / subject quick tiles open the Play screen; per-game tiles removed), `lib/learn/sprint.dart`, `pick.dart`, `spell.dart` (take Rounds instead of Questions; same rules), `lib/kit.dart` (`GameCtl.answer` takes `qs` from the round), the run `game` = `subject:type`, and the music track per subject
- Test: `test/play_screen_test.dart`

**Interfaces:**
- Play screen layout: SUBJECT dropdown → TOPIC dropdown (All topics + catalog topics with counts) → a grid of 7 type tiles. Unavailable tiles are greyed with "Not enough questions yet" and can't be tapped **(Review Focus 1)**. The last pick is remembered. Dropdowns are pixel-styled (a dark list sheet).
- Tapping a type → GameShell with the type's rules → engine with the rounds.
- [ ] **Step 1: Failing tests:**
  - choosing Science → topic list loads
  - an unavailable type can't be tapped
  - Sprint plays a round from a SprintRound and posts the run with `game: "science:sprint"`
- [ ] **Step 2–4:** implement, then `flutter test` and `flutter analyze` pass.
- [ ] **Step 5:** Commit `feat(app): subject/topic picker and round-based engines`.

### Task 8: Pop and Match engines (app)

**Files:**
- Create: `lib/learn/pop.dart`, `lib/learn/match.dart`
- Modify: `lib/learn/types.dart`
- Test: `test/pop_match_test.dart`

**Interfaces:**
- **Pop:** the prompt card on top; 4 option bubbles rise from the bottom with spring wobble at different speeds; tap the right one before it leaves the top.
  - A wrong tap or a missed correct bubble costs a heart (3 hearts); time per round 8 s, falling to 5 s.
  - A bubble pops into pixel bursts, with the existing sounds.
- **Match:** two columns of 4 tiles (left prompts, right shuffled answers); tap left then right.
  - Correct → both lock green with a link line. Wrong → wobble and a miss.
  - A round is done when 4 pairs are matched; 3 hearts per game; 10 rounds max. Score +1 per pair, +2 for a no-miss round.
- [ ] **Step 1: Failing tests:** Pop: tapping the correct bubble scores; letting it escape costs a heart. Match: a correct pair locks; a wrong pair costs a miss; finishing a round advances.
- [ ] **Step 2–4:** implement, then tests and analyze pass.
- [ ] **Step 5:** Commit `feat(app): Pop and Match engines`.

### Task 9: Sort and Order engines (app)

**Files:**
- Create: `lib/learn/sort.dart`, `lib/learn/order.dart`
- Modify: `lib/learn/types.dart`
- Test: `test/sort_order_test.dart`

**Interfaces:**
- **Sort:** two bucket zones (left/right, labelled); cards drop one at a time from the top; swipe or tap a side to send the card.
  - Correct → the card flies into the bucket. Wrong → it bounces back and costs a miss.
  - 6 cards per round, 3 hearts, a round time limit of 15 s falling to 9 s.
- **Order:** shuffled tiles in a pool; tap them in order to place them in slots; tap a slot to return its tile.
  - When the slots are full, the round is checked: correct → celebrate; wrong → shake, show the correct order for 1.4 s and cost a heart.
  - 3 hearts; 20 s per round.
- [ ] **Step 1: Failing tests:** Sort: correct and wrong sides. Order: a correct order scores; a wrong order costs a heart and shows the answer.
- [ ] **Step 2–4:** implement, then tests and analyze pass.
- [ ] **Step 5:** Commit `feat(app): Sort and Order engines`.

### Task 10: Leaderboard screen, climbed places and weekly reward (app)

**Files:**
- Create: `lib/leaderboard.dart`
- Modify: `lib/api.dart` (`leaderboard(period)`, `claimRewards()`), `lib/main.dart` (Leaderboard button; reward claim on launch with a dialog), `lib/kit.dart` (after a run, fetch my rank and show "You climbed N places!" if improved)
- Test: `test/leaderboard_test.dart`

**Interfaces:**
- Screen: WEEK/MONTH toggle, reset countdown (Doto), and rows of rank, pixel face, name and points. Crowns (pixel, yellow `#fedd5e`) for the top 3; my row highlighted; my rank pinned at the bottom if outside the top 50.
- An unverified child sees the board with a banner "Ask a grown-up to save your progress to join the leaderboard" → SaveProgress.
- The `results` music track plays on this screen.
- [ ] **Step 1: Failing tests:** an unverified child sees the banner; my row is highlighted; the climbed message appears when the rank improves.
- [ ] **Step 2–4:** implement, then tests and analyze pass.
- [ ] **Step 5:** Commit `feat(app): leaderboards, climb message and weekly rewards`.

## Part D — Web (levelup-web)

### Task 11: FMT design system rebuild

**Files:**
- Modify: `app/globals.css` (tokens per the Global Constraints, `.btn-special-*` (orange/navy/brand/dark/danger/green), grid overlay and dot-pattern utilities, selection colour, scrollbar), `app/layout.tsx` (Bricolage 300–800 + Doto), `components/ui/Button.tsx` (variants primary/secondary/darkButton/ghost/danger/outline, sizes sm/md/lg, framer-motion hover 1.02 / tap 0.97, loading spinner), `components/ui/Card.tsx` (hover lift, padding none/sm/md/lg)
- Create: `components/ui/Badge.tsx`, `SectionHeading.tsx`, `StepIndicator.tsx`, `Accordion.tsx`, `components/site/Navbar.tsx` (fixed, `h-16 md:h-20`, transparent → `bg-white/95 backdrop-blur-md` on scroll, active pill `layoutId`, mobile spring drawer), `components/site/Footer.tsx` (navy, 4 columns), `components/site/Blobs.tsx`
- Add dependency: `framer-motion`
- Test: `test/ui.test.ts` (pure helpers only, e.g. class builders for variants)

**Interfaces:**
- Component APIs as in the FMT reference (Button `variant`/`size`/`href`/`loading`; Card `hover`/`padding`; Badge `variant`; SectionHeading `eyebrow`/`title`/`subtitle`/`align`/`light`; StepIndicator `steps`/`current`).
- Existing Pixel and Pixi keep working; Pixel icons sit in `w-12 h-12 rounded-xl bg-orange/10` containers.
- [ ] **Step 1:** Implement with variant class builders unit-tested. **Step 2:** `npm test` and `npm run build` pass.
- [ ] **Step 3:** Commit `feat(web): FMT design system`.

### Task 12: Redesigned pages

**Files:**
- Modify: `app/page.tsx`, `app/start/page.tsx`, `app/play/page.tsx` (becomes the hub shell), `app/progress/page.tsx`, `app/save/page.tsx`, `app/login/page.tsx`, `app/privacy/page.tsx`, `components/CodeFlow.tsx`
- Create: `components/hub/HubShell.tsx` (sidebar `w-64` on desktop, collapsible; teal active item; items Play, Leaderboard, Progress, Settings; topbar with coins in Doto, streak and the pixel face; mobile bottom tab bar)

**Interfaces:**
- **Landing**, per the spec's section list:
  - hero (badge pill, orange-underlined H1, floating Pixi, pixel badges "+20 coins" and "Streak 3", blobs, grid overlay)
  - stats bar
  - subjects grid
  - how it works (3 steps)
  - 7 game types
  - leaderboard teaser
  - FAQ accordion
  - orange CTA banner (darkButton)
  - FMT block "Need a tutor? Find My Tutor offers a free first class →"
  - navy footer
- **`/start`:** StepIndicator, the same copy as phase 1.
- All pages use the FMT tokens and components. Scroll animations follow the reference.
- [ ] **Step 1:** Implement. **Step 2:** `npm test` and `npm run build` pass. **Step 3:** Commit `feat(web): FMT redesign of landing, onboarding, hub and account pages`.

### Task 13: Web audio and settings

**Files:**
- Create: `lib/sound.ts` (Web Audio: preload, `play(name, {pitch, vol})`, `music(track)` with crossfade, `applySettings()`; resumes the AudioContext on the first user gesture), `lib/settings.ts` (localStorage get/set with defaults per the Global Constraints), `app/settings/page.tsx`
- Modify: game components and the hub to trigger sounds (tap, coin with rising pitch, perfect, hit, over, best, whoosh on route change)
- Test: `test/settings.test.ts`

**Interfaces:**
- Settings page: FMT card with range sliders for Music and Sounds, a master Sound switch and a "Test sound" button.
- Music per subject (home/hub = `home`; in game = the subject track; leaderboard = `results`).
- [ ] **Step 1: Failing tests:** defaults; persistence; `applySettings` with master off sets the music gain to 0 immediately (fake AudioContext) **(Review Focus 4)**.
- [ ] **Step 2–4:** implement, then `npm test` and build pass.
- [ ] **Step 5:** Commit `feat(web): sound effects, music per subject and settings`.

### Task 14: Web picker and seven engines

**Files:**
- Create: `components/hub/Picker.tsx` (subject and topic `<select>`s styled per FMT plus a type grid), `components/games/Pop.tsx`, `Match.tsx`, `Sort.tsx`, `Order.tsx`, `app/play/[subject]/[type]/page.tsx` (with `?topic=`)
- Modify: `lib/run.ts` (round-based rules for all 7 types, matching the app numbers in Tasks 7–9), `components/games/GameFrame.tsx`, `Sprint.tsx`, `Pick.tsx`, `Spell.tsx` (rounds), `lib/client.ts` (`catalog`, `rounds`)
- Test: `test/engines.test.ts` (extend)

**Interfaces:**
- Engine rules are identical to the app (Tasks 7–9). Unavailable types are disabled with "Not enough questions yet" **(Review Focus 1)**. Keyboard support for every type. Run `game: subject:type`. The old `/play/[game]` route redirects to the new path.
- [ ] **Step 1: Failing tests:** `lib/run.ts` rules per type (Pop escape costs a heart; Match no-miss bonus; Sort wrong side; Order wrong order shows the answer).
- [ ] **Step 2–4:** implement, then `npm test` and build pass.
- [ ] **Step 5:** Commit `feat(web): subject/topic picker and seven game engines`.

### Task 15: Web leaderboard

**Files:**
- Create: `app/leaderboard/page.tsx`
- Modify: `lib/client.ts` (`leaderboard`, `claimRewards`), `components/games/GameFrame.tsx` (climb message), hub (reward dialog)

**Interfaces:**
- FMT table/card list: Week/Month toggle (pill), countdown in Doto, rows with rank, pixel face, name and points; yellow pixel crowns for the top 3; my row in `bg-brand/5`; my rank pinned. The unverified banner links to `/save`. The `results` track plays.
- [ ] **Step 1:** Implement. **Step 2:** `npm test` and build pass.
- [ ] **Step 3:** Commit `feat(web): leaderboards`.

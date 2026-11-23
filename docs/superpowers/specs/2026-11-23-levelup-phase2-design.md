# LevelUp phase 2: game types, topics, leaderboards, music, settings, FMT web redesign

Date: 2026-11-23 · Status: draft for approval · Builds on `2026-11-23-levelup-design.md` (phase 1 is merged locally on `main` in both repos)

## Intent

Make LevelUp deeper and stickier. Every subject offers several kinds of game. A child chooses the subject and topic they want to practise from dropdowns. Weekly and monthly leaderboards give them a reason to come back. The music is richer, with a proper settings screen for sound. The web version reaches parity with the app and is redesigned in the FindMyTutor site's design language, mixed with the LevelUp pixel art.

## Decided by the owner

- Leaderboards are weekly and monthly, per class, and **only verified students** (grown-up email verified) appear on them.
- **Seven game types** are available across all four subjects: Sprint, Quiz, Pop, Match, Sort, Order and Spell. The child chooses the **subject and topic from dropdowns**, then a game type.
- Music gets **more creative tracks**.
- A **Settings** screen offers separate music and sound volume and a master switch that turns all sound off.
- **Every feature is on the web too.**
- The web design follows the **FindMyTutor design system** (pasted reference, summarised below), mixed with pixel art.

## Goals

1. Subject and topic picker (both clients).
   - Subject dropdown: Maths, English, Science, GK.
   - Topic dropdown: "All topics" plus the topics that exist for that subject in the child's class.
   - Below them, the game types that can run for that selection. The last pick is remembered.
2. Seven game types (both clients), served by one endpoint that turns the bank's items into each type's format.

| Type | Mechanic | Source per subject |
|---|---|---|
| Sprint | right or wrong before the timer ends | tf items; mcq turned into "prompt → candidate answer" statements; Maths: generated |
| Quiz | question plus 4 tiles (the existing Pick engine) | mcq; tf as 2 tiles; Maths: generated with distractors |
| Pop | answer bubbles rise; pop the right one before they float away | mcq; Maths: generated |
| Match | pair 4 prompts with 4 answers by tapping | 4 short mcq items (answer ≤ 18 chars); Maths: generated pairs (expression ↔ value) |
| Sort | swipe or flick cards into 2 buckets | tf → TRUE / FALSE; Maths: even/odd, > or < a pivot, prime/composite (by class) |
| Order | tap tiles into the right order | English: words of a correct fill-gap sentence (answer filled in); Maths: sort 4–5 numbers or fractions; GK and Science: hidden when there is no ordered data |
| Spell | build the word from letters | spell items; GK and Science one-word answers (3–12 letters) |

   A type is offered for a subject and topic only if the server can supply at least 8 rounds for it at the child's class. The type list comes from the server.
3. Maths topic generators.
   - Split the single Sums curve into **per-topic generators**: addition, subtraction, multiplication, division, fractions, decimals, integers, equations, exponents, algebra, trig and quadratics.
   - Each topic has a class range, so the Maths topic dropdown is meaningful and every type above can draw on it.
   - The existing `sums` game keeps working (Sums = Maths + All topics + Sprint).
4. Leaderboards (both clients).
   - `GET /leaderboard?period=week|month` returns the top 50 for the caller's class plus the caller's own rank and points.
   - Points are the sum of `score` from runs in the period. Weeks run Monday to Sunday and months are calendar months, both in IST. Ties go to whoever reached the score first.
   - Only `emailVerified` students are listed. An unverified child sees the board plus a "Ask a grown-up to save your progress to join" prompt.
   - Each row shows the Pixi face, first name, class and points. Crowns go to the top 3. After a run the child sees "You climbed N places!", and the board shows a countdown to the reset.
   - Rewards: top 10 at week end gets bonus coins (50/30/20 for places 1–3, 10 for places 4–10). These are granted lazily the first time the child opens the app in the new week (idempotent per student and week).
5. Music and sound.
   - Generate **5 new music loops** besides the existing home and game tracks, one per mood:
     - **Maths:** funky, syncopated bass and claps.
     - **English:** bouncy, major-key, with a whistle-like lead.
     - **Science:** spacey arpeggios and a slow pad.
     - **GK:** adventure march with toms.
     - **Leaderboard/results:** a short triumphant loop.
   - Each has an A/B structure, a counter-melody and drum fills every 8 bars, so it doesn't feel repetitive. The track follows the chosen subject.
   - Same synth pipeline (`tool/gen_sounds.dart`); the web uses the same WAV files (compressed to OGG/MP3 if the size budget requires).
6. Settings (both clients).
   - Music volume slider, sound-effects volume slider, a master "Sound" switch (off silences everything), and haptics (app only).
   - Persisted locally (shared_preferences / localStorage).
   - Opened from a gear on Home / the hub.
7. Web parity and redesign.
   - Every feature above, plus web audio (sound effects and music, same tracks) with the same settings.
   - The whole web UI is re-skinned in the FMT design language below, with pixel art as the accent layer.

## Web design language (FindMyTutor x pixels)

From the FMT design system reference:

- **Colours (Tailwind v4 `@theme`):**

  | Token | Value |
  |---|---|
  | brand (teal) | `#4ea1a7` (dark `#3a8a90`, light `#6dbdc3`) |
  | orange | `#fc5b39` (dark `#e04a28`, light `#fd7a5e`) |
  | yellow | `#fedd5e` |
  | navy | `#024bad` |
  | red | `#fe3131` |
  | surface | `#f8fafc` |
  | surface-alt | `#eef6f7` |
  | heading | `#0a1628` |
  | body | `#374151` |
  | muted | `#6b7280` |
  | subtle | `#94a3b8` |
  | border | `#e2e8f0` |
  | border-dark | `#cbd5e1` |

  - **Roles:** orange is the primary CTA; teal is for trust, secondary actions and the active state in the dashboard/hub sidebar; navy is for hero headlines, the footer and dark sections; yellow is for ratings and crowns only.
- **Type:** Bricolage Grotesque 300–800. Type scale per the reference: hero H1 `text-4xl…xl:text-7xl font-extrabold`, eyebrow `text-sm font-semibold uppercase tracking-widest text-orange`, and so on. Doto dot-matrix is kept for scores, timers and points.
- **Layout:** `max-w-7xl mx-auto px-4 sm:px-6 lg:px-8`, sections `py-24`, alternating section backgrounds (white / surface / navy / orange CTA), and a fixed navbar `h-16 md:h-20` that becomes `bg-white/95 backdrop-blur-md` on scroll.
- **Components:**
  - Button variants primary / secondary / darkButton / ghost / outline / danger at sizes sm, md and lg, `rounded-xl min-h-[44px]`, with framer-motion hover scale 1.02 and tap 0.97.
  - `.btn-special-*` classes (hard 3px shadow, gloss, light sweep) for in-game actions.
  - Card `bg-white rounded-2xl border shadow-md` with a hover lift.
  - Badge, SectionHeading (fade-up), StepIndicator (onboarding steps) and Accordion (FAQ).
- **Motion:** framer-motion `whileInView` fade-ups, staggered children, card lift, floating hero badges and animated radial blobs (yellow and teal).
- **Background patterns:** the 60px square-grid overlay at 8% opacity, white dots on orange CTAs, and radial blobs.
- **Pixel mix:**
  - Pixi and game icons render as crisp SVG pixel sprites inside FMT cards and icon containers (`w-12 h-12 rounded-xl bg-orange/10`).
  - Hero: Pixi floats next to the headline, with pixel-art badges ("+20 coins", "Streak 3") as the floating badges.
  - In-game areas keep a dot-matrix backdrop. Scores use Doto.
  - Leaderboard crowns are pixel sprites in yellow.
- **Pages:**
  - landing (hero, stats bar, subjects grid, how it works, game types, leaderboard teaser, FAQ, orange CTA banner, navy footer)
  - `/start` (onboarding with StepIndicator)
  - `/play` (hub with sidebar or topbar: Play, Leaderboard, Progress, Settings; subject and topic dropdowns; game-type grid)
  - `/play/[type]`, `/leaderboard`, `/progress`, `/settings`, `/save`, `/login`, `/privacy`
- **Dependency added:** `framer-motion` only. The design calls for it, and no lighter option gives the same feel. Icons are pixel sprites instead of react-icons. Lenis smooth scroll is skipped (YAGNI).

## Non-goals

No new subjects. No speaking or writing games. No AI marking. No teacher dashboards. No real-money rewards. No push notifications. No chat.

## Anti-goals

Leaderboards that expose more than a first name and class. Unverified children on public boards. Game types that show broken or nonsensical rounds (for example Match with long answers, or Order with no ordered data); hide the type rather than show a bad round. Music that grates on repeat. Settings that don't persist.

## Architecture changes

- **API:**
  - `GET /api/v1/catalog?subject=` returns `{topics: [{id, name, count}], types: [{type, available}]}` for the caller's class.
  - `GET /api/v1/rounds?subject=&topic=&type=&n=` returns rounds in a per-type shape: `{type, rounds: [...]}`, where each round carries the question ids and topics used, for mastery tracking.
  - `POST /runs` takes `game = <subject>:<type>` (old ids like `sums` still accepted). Bests are tracked per subject:type.
  - `GET /leaderboard?period=` and `POST /me/rewards/claim` (weekly prize, idempotent).
- **Round shapes** (shared TypeScript and Dart models):
  - Sprint `{prompt, truth}`
  - Quiz `{prompt, options, answer}`
  - Pop `{prompt, options, answer}`
  - Match `{pairs: [{left, right}] x 4}`
  - Sort `{buckets: [a, b], cards: [{text, bucket}]}`
  - Order `{prompt, items (shuffled), answer (ordered)}`
  - Spell `{clue, answer}`
- **Leaderboard data:** aggregate `runs` per period with `$match {createdAt in period}` → `$group by studentId` → `$lookup` students where verified and grade match. Use an index on `runs {createdAt, studentId}`. Cache per class and period for 60 s in Mongo or memory. Fine at this scale; precomputed tables come later.
- **App:** a new Play screen (dropdowns plus a type grid) replaces the per-game home tiles; the four new engines are built on the existing kit; Settings screen; Leaderboard screen; `Sfx` gains per-channel volume and a master switch, and music per subject.
- **Web:** redesign plus the same screens; Web Audio playback with a small `useSound` hook for preload, play and volume; framer-motion.

## Content note

Narrow topics may have few items per class. Types disappear when there are fewer than 8 rounds, so the picker never offers an empty game. Growing the bank per topic is a follow-up for content work and the FMT tutor.

## Delivery

One plan, executed with subagents in phases:

1. API: catalog, rounds, Maths topic generators, leaderboard, rewards.
2. Sounds: 5 new tracks plus a WAV/OGG pipeline.
3. App: settings, Play screen with dropdowns, 4 new engines, leaderboard.
4. Web: design system rebuild and the redesign of every page.
5. Web: game engines, picker, leaderboard, settings and audio.
6. Final review and on-device and browser checks.

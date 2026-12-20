# Training Journal — Product spec (v1)

Status: agreed 2026-11-08. Decisions are referenced as `Dxx` (see [decisions.md](decisions.md)).

## 1. Problem

I train BJJ (gi and no-gi) and MMA. After class I forget what we drilled, what worked in sparring and what I need to fix. Notes in a notes app are unstructured, so I can't answer questions like "what have I done from bottom half guard in the last month?". I also collect technique videos (YouTube, Instagram, articles) that I can't find or compare later.

## 2. Users and goals

- **One user: me.** No accounts, no sharing (D21 covers access protection).
- Goals:
  1. Log a session in under a minute, right after training, by typing or dictating.
  2. Get structured data from that note without filling in forms.
  3. Browse my techniques by position × category × role.
  4. (Stretch) Keep a tagged library of external resources and compare them side by side.
- Portfolio + learning: the backend is my TypeScript learning vehicle; the iOS app is Swift practice without AI.

## 3. Scope

### v1 (six weekend blocks, mid-Dec → late Jan, D23)
- Training log end to end: capture → Claude extraction → stored → list/detail → edit core fields → browse techniques by tags.
- Deployed backend with protection (D21, D26).
- Golden-set eval for the extraction prompt (D17).

### Stretch (February, D18)
- Resource library, minimal cut: add a link (+ optional note) → metadata (oEmbed / Open Graph) → Claude suggests tags → I confirm → filter.

### v1.1
- Link resources to sessions.
- Edit UI for the read-only extras (rounds, partners, energy, injuries, class topic, instructor).

### Out of scope / later phases (the data model leaves room for them)
- Audio upload and server-side transcription (D2).
- Offline sync queue (D3).
- Weekly summary with drill suggestions.
- AI comparison across resources (using notes / transcripts).
- Timestamps inside videos.
- Local archive: my notes, metadata and transcripts always; a local file only for content I have rights to (YouTube's ToS generally forbids downloading).
- MCP server over my training data; a weekly "coach" agent (Claude Agent SDK).
- Accounts, sharing, multiple users.

## 4. User flows

### 4.1 Log a session (v1)
1. Open the app → **New session**.
2. Date defaults to today (date picker, D13); pick a session type (`bjj_gi` / `bjj_nogi` / `mma`).
3. Type or dictate the note. The text is saved as a local draft while typing (D3).
4. Tap **Save** → `POST /sessions`. A spinner shows while Claude processes it (3–20 s, D15).
5. Success → the session detail opens with techniques, worked / fix and extras. The draft is cleared.
6. Failure:
   - Network error → the draft stays; tap Save again later.
   - Claude failure → the session is saved with `status = failed` and the raw note is safe; the detail screen shows **Retry** (`POST /sessions/:id/extract`).

### 4.2 Fix the extraction (v1)
1. Session detail → tap a technique → edit name / position / role / category / outcome, or delete it.
2. Edit worked / fix lists.
3. Edited techniques are marked `editedByUser` and survive re-extraction (D12).

### 4.3 Browse techniques (v1)
1. **Techniques** tab → filters: position, category, role, domain, outcome, session type.
2. Filtering on a parent position includes its children (open_guard includes butterfly, x_guard, …, D7).
3. Tap a technique → jump to its session.

### 4.4 Add a resource (stretch)
1. **Library** → **Add link** → paste a URL, optionally type a one-line note.
2. Backend fetches metadata: YouTube oEmbed; otherwise Open Graph; otherwise I type a title (D19, D20).
3. Claude suggests up to 3 tags (position × category × role?), shown as `suggested`.
4. I confirm, remove or add tags → they become `confirmed`.
5. Filter the library, e.g. "half_guard × sweep", and see the results side by side.

## 5. Vocabulary (fixed, D5–D9)

Defined once in `backend/src/vocabulary.ts`; mirrored in a Swift enum with an `unknown(String)` fallback. Stored as text in Postgres. No free-text tags.

| Axis | Values |
|---|---|
| Session type | `bjj_gi`, `bjj_nogi`, `mma` |
| Domain | `grappling`, `striking` (decides which position/category values are valid) |
| Grappling positions | `standing`, `closed_guard`, `half_guard`, `open_guard`, `side_control`, `mount`, `back`, `north_south`, `knee_on_belly`, `turtle`, `front_headlock`, `leg_entanglement` |
| ↳ children of `open_guard` | `butterfly`, `x_guard`, `de_la_riva`, `spider_lasso`, `single_leg_x`, `k_guard` |
| Striking positions | `long_range`, `pocket`, `clinch`, `cage`, `ground_top`, `ground_bottom` |
| Grappling categories | `takedown`, `takedown_defense`, `pass`, `retention`, `sweep`, `escape`, `submission`, `back_take`, `control`, `transition` |
| Striking categories | `entry`, `combo`, `counter`, `defense`, `footwork` |
| Role | `top`, `bottom`, `neutral` (nullable) |
| Outcome | `drilled`, `hit_in_sparring`, `failed`, `got_caught` |

Rules:
- Claude tags the **most specific** position it can (butterfly, not open_guard).
- Position and category may be **null** when the note doesn't fit the vocabulary (D9). The "untagged" bucket shows where the vocabulary needs to grow.
- Parent/child is one level deep only.
- Adding a value = one line in `vocabulary.ts` + one Swift case. No DB migration (D8).

## 6. Data model

> **Status: proposal by Claude, not yet mine.** Before Block 3, I redraft the tables myself from the user flows (§4) and the AI output (§7) without looking at this section. Then I diff my version against this one, decide each difference, record the choices in `decisions.md`, and replace this section with my version.

```
sessions
  id                  uuid pk
  date                date            -- from the app, never inferred (D13)
  type                text            -- session type enum
  raw_note            text            -- immutable source of truth (D12), max ~10k chars (D21)
  status              text            -- pending | processed | failed
  extraction_version  text            -- prompt + schema version used
  error               text?           -- last extraction error, for display/debug
  worked              text[]
  fix                 text[]
  extras              jsonb           -- { rounds, partners[], energy, injuries[], classTopic, instructor }
  created_at, updated_at  timestamptz

techniques
  id                  uuid pk
  session_id          uuid fk → sessions (on delete cascade)
  ord                 int             -- order within the note
  name                text            -- free text, e.g. "shin-to-shin sweep"
  domain              text            -- grappling | striking
  position            text?
  role                text?
  category            text?
  outcome             text?
  edited_by_user      boolean default false

-- stretch (February)
resources
  id                  uuid pk
  url                 text unique
  source              text            -- youtube | instagram | article | other
  title, author, thumbnail_url, note   text?
  created_at          timestamptz

resource_tags
  resource_id         uuid fk → resources (cascade)
  position            text
  category            text
  role                text?
  status              text            -- suggested | confirmed

-- v1.1
session_resources
  session_id          uuid fk → sessions
  resource_id         uuid fk → resources
```

Later phases attach by foreign key without changing the tables above: `transcripts` and `video_timestamps` (→ resources), `archive_files` (→ resources), `weekly_summaries` (date range, references sessions).

## 7. AI features

### 7.1 Session extraction (v1)
- **Input:** `rawNote` + session type. The system prompt is generated from `vocabulary.ts` and stays byte-stable between calls (cache-friendly).
- **Output:** structured outputs through the TypeScript SDK (`messages.parse` with a Zod schema). The schema is built from the same Zod enums, so invalid tags can't come back.

  ```
  {
    techniques: [{ name, domain, position|null, role|null, category|null, outcome|null }],
    worked: string[],
    fix: string[],
    extras: { rounds|null, partners: string[], energy: 1..5|null, injuries: string[], classTopic|null, instructor|null }
  }
  ```
- **Model:** `claude-opus-5-5` via `CLAUDE_MODEL` (D16). Effort low/medium to keep latency down.
- **Failure handling:**
  - 429 / 5xx / network → SDK retries (2 by default).
  - Still failing, `stop_reason` refusal or max_tokens, or schema validation error → `status = failed`, `error` stored, raw note kept. Retry via `POST /sessions/:id/extract`.
  - Re-extract never overwrites techniques with `edited_by_user = true` (D12).
- **Cost:** ~2.5k input + ~1k output tokens (plus thinking) ≈ $0.03–0.05 per session. At ~4 sessions/week: under $1/month.
- **Quality:** golden set of ~10 real notes with expected output; `eval/run.ts` diffs actual vs expected. Run it on every prompt or vocabulary change (D17).

### 7.2 Resource tag suggestion (stretch)
- **Input:** title, channel/author, source, my optional one-line note.
- **Output:** up to 3 `{ position, category, role|null }`, stored as `suggested`.
- **Failure:** no suggestions; I tag by hand. Never blocks saving the resource.
- **Cost:** ≈ $0.01–0.02 per resource.

### 7.3 Later (schema only, not planned in detail)
Weekly summary + drill suggestions; cross-resource comparison; MCP server; weekly coach agent.

## 8. iOS screens

| Screen | v1 | Notes |
|---|---|---|
| Settings | ✓ | Backend URL + bearer token (Keychain). Entered at runtime, never compiled in. |
| Session list | ✓ | Grouped by date; status badge for pending/failed. |
| New session | ✓ | Date picker (today), type picker, note field with dictation; draft persisted. |
| Session detail | ✓ | Techniques, worked/fix (editable), extras (read-only), Retry if failed. |
| Technique edit | ✓ | Pickers from the vocabulary; nullable fields. |
| Technique browser | ✓ | Filters: position × category × role (+ domain, outcome, type). |
| Library list / Add link / Confirm tags / Side-by-side | stretch | |

## 9. API

All endpoints except `/health` require `Authorization: Bearer <API_TOKEN>`. JSON in, JSON out, validated with Zod. Details in [architecture.md](architecture.md).

| Method | Path | Purpose |
|---|---|---|
| GET | `/health` | Liveness (no auth) |
| GET | `/vocabulary` | All enums + parent relations (for the app and drift checks) |
| POST | `/sessions` | `{ date, type, rawNote }` → 201 with the session (processed or failed) |
| GET | `/sessions?from&to&type` | List |
| GET | `/sessions/:id` | Detail with techniques |
| PATCH | `/sessions/:id` | Edit worked / fix |
| DELETE | `/sessions/:id` | Delete (cascades techniques) |
| POST | `/sessions/:id/extract` | Retry / re-extract (skips edited techniques) |
| PATCH | `/techniques/:id` | Edit a technique (sets `edited_by_user`) |
| GET | `/techniques?position&category&role&domain&outcome&type` | Browse with parent roll-up |
| POST | `/resources` | Stretch: `{ url, note? }` |
| GET | `/resources?position&category&role` | Stretch |
| PATCH | `/resources/:id/tags` | Stretch: confirm / change tags |
| DELETE | `/resources/:id` | Stretch |

## 10. Edge cases

- **Empty or very short note** → 400 from Zod (min length); nothing is saved.
- **Huge note** → 400 above ~10k characters (D21).
- **Note with no techniques** (e.g. "rest day, light rolling") → processed with an empty techniques list; still useful for energy/injuries.
- **Note mixes gi and striking** → each technique carries its own `domain`.
- **Duplicate resource URL** (stretch) → 409 with the existing resource.
- **oEmbed / OG fetch fails** (stretch) → save with the typed title, no error.
- **Vocabulary value unknown to an old app build** → Swift `unknown(String)`; shown as raw text.

## 11. Risks and open questions

| Risk / question | Mitigation / next step |
|---|---|
| Synchronous Opus latency (with thinking) feels slow | Low/medium effort, spinner, 60 s iOS timeout; async processing is the fallback in a later phase. |
| Vocabulary drift between TS and Swift | `unknown(String)` fallback; a check of Swift cases against `GET /vocabulary`. |
| Learning pace compresses the blocks | Library is already a stretch goal; holiday buffer; block 6 is a buffer. |
| On-device builds expire after 7 days with a free Apple ID | **Decided (D29):** simulator during development; after deploy, free-account device build re-installed weekly; paid account only if needed. Device builds before deploy would need the Mac's LAN IP + an ATS exception for HTTP, so avoid them. |
| Hosting provider (Railway / Render / Fly) and backups | **Open:** decide before block 5 (pg_dump or provider snapshots). |
| Copyright on archived content (later phase) | Archive my notes, metadata and transcripts only; files only for content I have rights to. |
| Secret leakage in a public repo | See [security.md](security.md). |

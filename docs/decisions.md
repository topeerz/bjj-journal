# Decision log

Short log of product and architecture decisions. Add new entries at the bottom; when a decision changes, add a new entry that says "Supersedes Dxx" instead of editing the old one.

| # | Date | Decision | Why |
|---|---|---|---|
| D1 | 2026-11-08 | The training log is the spine of v1. The resource library may slip. | One AI call, a daily habit, and it produces the data the library links to later. |
| D2 | 2026-11-08 | Capture = a text field + iOS keyboard dictation. No audio pipeline. | Zero extra infrastructure; the backend only ever sees text. |
| D3 | 2026-11-08 | The app is used after training, not during it. Online-only, no sync queue; unsent text is kept as a local draft. | Logging happens with a connection; a sync queue isn't worth the work. |
| D4 | 2026-11-08 | Session types: `bjj_gi`, `bjj_nogi`, `mma`. | What I actually train. |
| D5 | 2026-11-08 | v1 vocabulary has both a grappling and a striking axis. | I train MMA. Risk: a bigger enum and more prompt tuning; mitigated by keeping the lists short. |
| D6 | 2026-11-08 | `role` (top / bottom / neutral, nullable) is a separate field next to position × category. | Keeps the position list short; "bottom half guard" becomes a simple filter. |
| D7 | 2026-11-08 | Positions can have an optional parent, one level deep (e.g. butterfly → open_guard). Claude tags the most specific position; filtering on a parent includes its children. | Adding positions stays easy without losing "show me all open guard". |
| D8 | 2026-11-08 | The vocabulary is defined in code in one source file, `backend/src/vocabulary.ts` (const arrays → Zod enums + prompt text). Postgres uses text columns, not pg enums. The Swift enum has an `unknown(String)` fallback. | Adding a value = 1 TS line + 1 Swift case, no DB migration, and older app builds don't crash. |
| D9 | 2026-11-08 | Off-vocabulary techniques keep their free-text name with position/category left null. No `other` value. | Filters stay clean; nulls show where the vocabulary has gaps. |
| D10 | 2026-11-08 | Claude extracts: techniques (name, domain, position, role, category, outcome), worked[], fix[], rounds, partners (first names), energy 1–5, injuries, class topic, instructor. | Extraction is nearly free: it's just the output schema. |
| D11 | 2026-11-08 | Save first, edit afterwards (no review screen). In v1 only techniques, outcome and worked/fix are editable; the other extras are read-only until v1.1. | Low friction after training; less SwiftUI form work. |
| D12 | 2026-11-08 | The raw note is immutable and the source of truth. `extractionVersion` is stored; a re-extract endpoint exists; techniques edited by hand are flagged and never silently overwritten. | Prompt or vocabulary changes can be applied to old sessions. |
| D13 | 2026-11-08 | The session date comes from an app date picker (default today). Claude never infers dates. Multiple sessions per day are allowed. | Avoids silent date errors. |
| D14 | 2026-11-08 | Storage: a `techniques` table + a JSONB `extras` column on `sessions`. | Filtering by position × category is the core value; library tags reuse the same columns. |
| D15 | 2026-11-08 | Synchronous processing: insert the session as pending → call Claude → mark processed or failed. A retry endpoint exists. No queue in v1. | The simplest option that still never loses a note. |
| D16 | 2026-11-08 | Extraction model: Claude Opus 5.5 (`claude-opus-5-5`), set through the `CLAUDE_MODEL` env var. | Best at messy, jargon-heavy dictation; under $1/month at my volume. |
| D17 | 2026-11-08 | Golden set of ~10 real notes with expected output + an eval script. | Makes prompt/vocabulary changes and re-extraction safe. |
| D18 | 2026-11-08 | The resource library is a stretch goal after v1 (February). Session ↔ resource links come in v1.1. | Protects the training log's ship date. |
| D19 | 2026-11-08 | Library tag suggestions use the oEmbed title + channel + an optional one-line note. No YouTube Data API, no transcripts. | No extra credentials or quotas. |
| D20 | 2026-11-08 | Non-YouTube links: best-effort Open Graph (og:title / og:image), falling back to a typed title. No Meta/Instagram integration. | Instagram oEmbed needs a Meta app token. |
| D21 | 2026-11-08 | Protection: static bearer token (server env var + iOS Keychain), Anthropic Console spend limit, `@fastify/rate-limit`, Zod max length on `rawNote` (~10k characters). | Every open endpoint call spends API credits and exposes the journal. |
| D22 | 2026-11-08 | Local Postgres 17 runs through Docker Compose. | Matches production; easy to reset. |
| D23 | 2026-11-08 | The six v1 weekend blocks run mid-December → late January. November to mid-December = TS basics, aimed at this project. | Fits the existing week-by-week learning plan. |
| D24 | 2026-11-08 | Backend first; iOS starts in block 3 with one evening a week. | I'm fastest in Swift; the UI is built against the real API. |
| D25 | 2026-11-08 | Monorepo: `backend/`, `ios/`, `docs/`. | One repo for the portfolio; the docs sit next to the code. |
| D26 | 2026-11-08 | The Claude API key exists only in backend env (`.env` locally, the host's secret store in production). Separate dev and prod keys, each with a spend limit. Logs redact auth headers. | The key must never reach the app, the repo or the logs. |
| D27 | 2026-11-08 | Layered secret guardrails: `.gitignore` → lefthook pre-commit gitleaks → GitHub push protection → CI gitleaks → Claude Code deny rules + a hook that blocks `--no-verify`. | A local hook alone can be bypassed. |
| D28 | 2026-11-08 | Public GitHub repo (portfolio). Guardrails are in place before the first commit. | Push protection is free for public repos, and public code demands it. |
| D29 | 2026-11-12 | iOS runs on the simulator during development (blocks 3–5), against the local backend at `localhost`. After deploy, daily use = a device build signed with a free Apple ID (re-install from Xcode every 7 days). The paid developer account ($99/year) only if the weekly re-install gets annoying or TestFlight is wanted. | No paid account; the simulator needs none and reaches localhost directly. Free provisioning covers everything v1 needs (Keychain included). |
| D30 | 2026-12-20 | Tests use Node's built-in runner (`node:test` + `node:assert`) through tsx (`npm test`), with `*.test.ts` files next to the code. Routes are tested with Fastify `app.inject()`. Tests never call the real Claude API: the client is injected and faked. Extraction quality is measured separately by the golden-set eval (D17), run by hand. CI runs typecheck + tests with no secrets. | No extra test framework to learn; Fastify's docs use the same runner. A fake client keeps tests free, fast and deterministic, and lets them cover the failure paths. Keeping the API key out of CI shrinks where it can leak. |

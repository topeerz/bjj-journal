# Training Journal — Roadmap

Budget: ~5 h/week = **Evening 1** (~1 h) + **Evening 2** (~1 h) + **Weekend** block (2–3 h).
Rules: I write the code (TS = learning mode, Swift = AI-free). Small steps, one small commit per task where it makes sense.
Milestones from my learning plan: TS basics Nov–Dec · first endpoint by mid-Dec · DB in Jan · deploy by late Jan.

---

## Step 0 — Secret guardrails (week of Nov 9; before the first commit)

See [security.md §4](security.md#4-guardrails-against-committing-secrets-d27).

- [ ] Evening 1: `brew install lefthook gitleaks`; `git init`; write `.gitignore` + `backend/.env.example`
- [ ] Evening 1: write `lefthook.yml` (pre-commit gitleaks on staged changes); `lefthook install`
- [ ] Evening 2: write `.claude/settings.json` (deny real `.env` files) + `.claude/hooks/block-no-verify.sh`
- [ ] Evening 2: write `.github/workflows/gitleaks.yml`
- [ ] Weekend: run the verification checklist in security.md (fake key blocked, Claude denied `.env`, `--no-verify` blocked)
- [ ] Weekend: commit `chore: secret guardrails`; commit `docs: spec, architecture, security, roadmap, decisions, CLAUDE.md`
- [ ] Weekend: create the public GitHub repo, enable secret scanning + push protection, push, check that CI is green

---

## Prep — project tasks alongside TS learning (Nov 16 → Dec 11)

The TypeScript learning itself (Handbook chapters, Exercism, notes in `notes/swift-vs-ts.md`) is scheduled week by week in the **Career Plan** doc, which is the single source for learning tasks. This section lists only the project work that builds on it. Fit each task into whichever week its prerequisite chapter lands in.

- [ ] `backend/` set up: `package.json`, `tsconfig.json` (`strict` + `noUncheckedIndexedAccess`), a "hello" script run with `tsx` *(after Node basics)*
- [ ] `src/vocabulary.ts`: const arrays with parents → derived union types → Zod enums; a small script that prints the vocabulary *(after literal types / `as const`)*
- [ ] Extraction output schema in Zod, built from the vocabulary enums (domain-dependent position/category) *(after narrowing + Zod basics)*
- [ ] `src/config.ts`: Zod-validated env, fail fast at startup
- [ ] Script: call Claude with structured output on one hard-coded note and print the result (dev API key in `.env`; spend limit set in the Console) *(the Career Plan's "First API call" week)*
- [ ] Generate the system prompt text from `vocabulary.ts`; run the script on 3 real notes; adjust the prompt
- [ ] Toy Fastify server: `GET /health`, logger with redaction, Zod validation on a toy `POST /echo`
- [ ] Redraft the data model myself from spec §4 and §7 (without reading §6); diff against Claude's proposal; log decisions; replace §6 *(before Block 3)*
- [ ] Golden set: collect a real note after every training session from now on; by Dec 11, at least 10 notes with expected output written by hand into `eval/fixtures.json`

---

## Block 1 — First endpoint (Dec 12–13) → *first endpoint by mid-Dec*

- [ ] Weekend: Fastify skeleton in `src/server.ts` (config, logger, error handler)
- [ ] Weekend: auth `onRequest` hook (bearer token, constant-time compare; `/health` exempt)
- [ ] Weekend: `GET /vocabulary`
- [ ] Weekend: `POST /sessions` with an in-memory store + `services/extraction.ts` → returns a processed session
- [ ] Weekend: test with curl/HTTPie; commit each piece separately

## Block 2 — Extraction quality + failure paths (Dec 14–20)

- [ ] Evening 1: `eval/run.ts`: run extraction over fixtures, diff against expected output, print a score
- [ ] Evening 2: tune the prompt with the eval; record `extractionVersion`
- [ ] Weekend: failure paths: SDK errors, refusal / max_tokens, Zod failure → `status = failed`, error stored
- [ ] Weekend: `POST /sessions/:id/extract` (retry) against the in-memory store

## Holiday buffer (Dec 21–27)

- [ ] Catch up on anything that slipped. No new scope.

## Block 3 — Database (Dec 28 → Jan 3) → *DB in Jan*

- [ ] Evening 1: `docker-compose.yml` with Postgres 17; connect with `psql`
- [ ] Evening 2: Drizzle `db/schema.ts` for `sessions` + `techniques`; first migration
- [ ] Weekend: replace the in-memory store with Drizzle (insert pending → update processed/failed; techniques in a transaction)
- [ ] **iOS evening:** Xcode project in `ios/` (run on the simulator against `localhost`, D29); Settings screen (URL + token in Keychain); New session screen with draft persistence

## Block 4 — Read, edit, filter (Jan 4–10)

- [ ] Evening 1: `GET /sessions`, `GET /sessions/:id`
- [ ] Evening 2: `PATCH /sessions/:id`, `PATCH /techniques/:id` (`edited_by_user`), `DELETE`s
- [ ] Weekend: `GET /techniques` with filters + parent roll-up; re-extract keeps edited techniques
- [ ] **iOS evening:** Session list + Session detail (with Retry for failed sessions)

## Block 5 — Deploy + hardening (Jan 11–17) → *deploy by late Jan*

- [ ] Evening 1: pick the host (Railway / Render / Fly); create managed Postgres; set secret env vars (prod Claude key, new `API_TOKEN`)
- [ ] Evening 2: `@fastify/rate-limit`; Zod max on `rawNote`; prod Console workspace + spend limit
- [ ] Weekend: deploy, run migrations on deploy; first device build (free Apple ID, D29) and smoke test from the phone; set up backups
- [ ] **iOS evening:** Technique edit + Technique browser (filters)

## Block 6 — Buffer + polish (Jan 18–24)

- [ ] Use the app after every training session for a week; fix the friction
- [ ] Re-run the eval on real notes; tune the prompt
- [ ] Vocabulary drift check: Swift cases vs `GET /vocabulary`
- [ ] Install on the phone with a free Apple ID (D29) pointed at the deployed backend; set a weekly reminder to re-install from Xcode
- [ ] **v1 done**: tag `v1.0`

---

## Stretch — Resource library (February, blocks 7–8)

- [ ] `resources` + `resource_tags` tables and migration
- [ ] `POST /resources`: YouTube oEmbed → Open Graph → manual title; 409 on a duplicate URL
- [ ] Tag suggestion service (up to 3 suggestions, `suggested` status)
- [ ] `GET /resources` with filters; `PATCH /resources/:id/tags` to confirm
- [ ] iOS: Library list, Add link, Confirm tags, side-by-side filter view

## v1.1 (later)

- [ ] `session_resources`: link resources to sessions
- [ ] Edit UI for extras (rounds, partners, energy, injuries, class topic, instructor)

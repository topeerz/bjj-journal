# Training Journal — Architecture

See [spec.md](spec.md) for the product side and [security.md](security.md) for key handling and guardrails.

## 1. Components

```mermaid
flowchart LR
    subgraph Phone["iPhone"]
        App["SwiftUI app<br/>(drafts locally,<br/>bearer token in Keychain)"]
    end

    subgraph Host["Backend host (Railway / Render / Fly — TBD)"]
        API["Fastify server<br/>auth hook · rate limit · Zod validation"]
        Svc["Services<br/>extraction · metadata (stretch)"]
        DB[("Postgres 17<br/>via Drizzle")]
        Env["Secret env vars<br/>ANTHROPIC_API_KEY · API_TOKEN<br/>DATABASE_URL · CLAUDE_MODEL"]
    end

    Claude["Claude API<br/>(claude-opus-5-5)"]
    YT["YouTube oEmbed<br/>(stretch)"]
    OG["Web pages / Open Graph<br/>(stretch)"]

    App -- "HTTPS + Bearer API_TOKEN" --> API
    API --> Svc
    API --> DB
    Svc --> DB
    Svc -- "x-api-key (server only)" --> Claude
    Svc --> YT
    Svc --> OG
    Env -.-> API
```

| Component | Responsibility | Tech |
|---|---|---|
| iOS app | Capture, display, edit, filter. Holds only the backend URL and the app bearer token. | SwiftUI, URLSession, Keychain, local draft storage |
| Fastify server | Auth, rate limiting, request/response validation, routing | Fastify, Zod, `@fastify/rate-limit` |
| Extraction service | Builds the prompt from the vocabulary, calls Claude, validates the result | `@anthropic-ai/sdk` structured outputs, Zod |
| Metadata service (stretch) | oEmbed for YouTube, Open Graph for other URLs | `fetch` |
| Database | Sessions, techniques, (stretch) resources and tags | Postgres 17, Drizzle ORM + migrations |
| Vocabulary | Single source of truth for every enum | `backend/src/vocabulary.ts` |

## 2. Repository layout (D25)

```
bjj_journal/
├── CLAUDE.md
├── docs/                      spec, architecture, security, roadmap, decisions
├── backend/
│   ├── .env.example           placeholders only — real .env is gitignored
│   ├── docker-compose.yml     local Postgres 17
│   ├── src/
│   │   ├── server.ts          Fastify setup, plugins, hooks
│   │   ├── config.ts          Zod-validated env (fail fast)
│   │   ├── vocabulary.ts      enums + parents → Zod + prompt text
│   │   ├── routes/            sessions.ts, techniques.ts, vocabulary.ts, (resources.ts)
│   │   ├── services/          extraction.ts, (metadata.ts, tagging.ts)
│   │   └── db/                schema.ts, client.ts, migrations/
│   └── eval/
│       ├── fixtures.json      ~10 real notes + expected output
│       └── run.ts             runs extraction and diffs
└── ios/
    └── TrainingJournal/       Xcode project
```

## 3. Configuration

| Variable | Used by | Notes |
|---|---|---|
| `DATABASE_URL` | Drizzle | Local: Docker Compose. Production: host-managed Postgres. |
| `ANTHROPIC_API_KEY` | Extraction service | **Server only.** Separate dev/prod keys (D26). |
| `CLAUDE_MODEL` | Extraction service | Default `claude-opus-5-5` (D16). |
| `API_TOKEN` | Auth hook | Long random string; the same value is pasted once into the iOS Settings screen. |
| `PORT`, `LOG_LEVEL` | Fastify | Optional. |

`config.ts` parses `process.env` with a Zod schema at startup and exits if anything is missing. That's the only place code reads `process.env`.

## 4. Request pipeline

Every request passes through, in order:

1. **Rate limit** (`@fastify/rate-limit`, e.g. 30 req/min) — protects against runaway clients and bugs.
2. **Auth hook** (`onRequest`) — compares the bearer token with `API_TOKEN` in constant time; 401 otherwise. `/health` is exempt.
3. **Zod validation** of params, query and body (e.g. `rawNote` 1–10,000 characters).
4. **Handler** → services → DB.
5. **Error handler** — maps errors to `{ error: { code, message } }`; never returns stack traces, config values or raw upstream error bodies.

The logger redacts the `authorization` and `x-api-key` headers.

## 5. Endpoints

| Method | Path | Request | Response |
|---|---|---|---|
| GET | `/health` | — | `200 { ok: true }` |
| GET | `/vocabulary` | — | `{ sessionTypes, domains, positions: [{id, domain, parent?}], categories: [{id, domain}], roles, outcomes }` |
| POST | `/sessions` | `{ date: "YYYY-MM-DD", type, rawNote }` | `201 Session` (status `processed` or `failed`) |
| GET | `/sessions` | `?from&to&type` | `Session[]` (without techniques) |
| GET | `/sessions/:id` | — | `Session` with `techniques[]` |
| PATCH | `/sessions/:id` | `{ worked?, fix? }` | `Session` |
| DELETE | `/sessions/:id` | — | `204` |
| POST | `/sessions/:id/extract` | — | `Session` (re-extracted; edited techniques kept) |
| PATCH | `/techniques/:id` | `{ name?, position?, role?, category?, outcome? }` | `Technique` (`editedByUser = true`) |
| DELETE | `/techniques/:id` | — | `204` |
| GET | `/techniques` | `?position&category&role&domain&outcome&type` | `Technique[]` with session date/type; a parent position includes its children |
| POST | `/resources` *(stretch)* | `{ url, note? }` | `201 Resource` with suggested tags; `409` on a duplicate URL |
| GET | `/resources` *(stretch)* | `?position&category&role` | `Resource[]` |
| PATCH | `/resources/:id/tags` *(stretch)* | `{ tags: [{position, category, role?}] }` | `Resource` (tags confirmed) |
| DELETE | `/resources/:id` *(stretch)* | — | `204` |

Errors: `400` validation, `401` auth, `404` not found, `409` conflict, `429` rate limit, `500` unexpected. A Claude failure during `POST /sessions` is **not** an HTTP error: the session is returned with `status: "failed"`.

## 6. Data flow: logging a session

```mermaid
sequenceDiagram
    autonumber
    participant App as iOS app
    participant API as Fastify
    participant DB as Postgres
    participant X as Extraction service
    participant C as Claude API

    App->>App: keep note as local draft
    App->>API: POST /sessions {date, type, rawNote}<br/>Authorization: Bearer
    API->>API: rate limit → auth → Zod validate
    API->>DB: INSERT session (status = pending)
    API->>X: extract(rawNote, type)
    X->>C: messages.parse(system = vocabulary prompt,<br/>output schema = Zod)
    alt success
        C-->>X: structured JSON
        X->>X: Zod validate
        X-->>API: extraction
        API->>DB: INSERT techniques, UPDATE session<br/>(status = processed, extraction_version)
        API-->>App: 201 Session (processed)
        App->>App: clear draft
    else Claude error / refusal / invalid output
        C-->>X: error
        X-->>API: failure
        API->>DB: UPDATE session (status = failed, error)
        API-->>App: 201 Session (failed)
        App->>App: clear draft, show Retry
    end
    Note over App,API: Network failure before the response → draft stays, user retries Save
```

Re-extraction (`POST /sessions/:id/extract`) runs steps 5–9 against the stored `raw_note`; it replaces only techniques with `edited_by_user = false`.

## 7. Where data lives

| Data | Location |
|---|---|
| Raw notes, sessions, techniques, resources | Postgres (host-managed in production, Docker locally) |
| Unsent note draft | iOS local storage (cleared after the server responds) |
| Backend URL, app bearer token | iOS Keychain |
| Claude API key | Backend env only (local `.env`, host secret store) |
| Golden-set fixtures | `backend/eval/fixtures.json` (my own notes; no secrets) |

## 8. Deployment (block 5)

- Single Node process + managed Postgres on one host (provider decided before block 5).
- Migrations run with Drizzle Kit on deploy.
- Secrets set in the host dashboard, never in the repo.
- Backups: provider snapshots or a scheduled `pg_dump` (decided with the host).
- An Anthropic Console spend limit on the prod workspace.

# Training Journal — Security

Two goals:
1. **The Claude API key never leaves the backend**: not in the app, the repo, the logs, or an AI transcript.
2. **No secret ever lands in git.** The repo is public (D28).

Decisions: D21, D26, D27, D28 in [decisions.md](decisions.md).

## 1. What is secret

| Secret | Where it lives | Who can see it |
|---|---|---|
| `ANTHROPIC_API_KEY` (dev) | `backend/.env` on my Mac (gitignored) | Backend process only |
| `ANTHROPIC_API_KEY` (prod) | Host secret store (Railway / Render / Fly variables) | Backend process only |
| `API_TOKEN` (app → backend) | Backend env + iOS Keychain (typed once in Settings) | Backend + my phone |
| `DATABASE_URL` with password | Backend env / host | Backend process only |

**Not secret:** the backend URL, model name, vocabulary, golden-set fixtures (my own notes; keep them free of anything private).

## 2. Claude API key handling

- Only `backend/src/config.ts` reads `process.env`, validated with a Zod schema at startup; the process exits if a variable is missing.
- The key is passed only to the Anthropic SDK client. It's never put in a response, a log line, an error message or a DB row.
- Fastify logger `redact` covers `req.headers.authorization` and `req.headers["x-api-key"]`.
- The error handler returns `{ error: { code, message } }` only. No stack traces, no config, no raw upstream error bodies.
- **Separate dev and prod keys**, each in its own Anthropic Console workspace with a **monthly spend limit**, so a leaked key has a capped cost.
- The iOS app **never** holds the Claude key. It holds only `API_TOKEN`:
  - entered at runtime in Settings and stored in the Keychain;
  - never in source, `Info.plist`, `.xcconfig`, asset catalogs or build settings (anything in the bundle can be extracted from the .ipa);
  - it only reaches my rate-limited backend; I rotate it by changing one env var and re-pasting it.

## 3. Backend access protection (D21)

| Layer | Protects against |
|---|---|
| Bearer token check (`onRequest` hook, constant-time compare) | Strangers spending credits or reading the journal |
| `@fastify/rate-limit` (~30 req/min) | Runaway client loops, scripted abuse with a leaked token |
| Zod max length on `rawNote` (~10k characters) | Huge prompts that cost a lot per call |
| Console spend limit | The worst case, if everything else fails |
| HTTPS only (host-provided TLS) | Token sniffing |

## 4. Guardrails against committing secrets (D27)

Layered, because each one alone can fail or be bypassed:

| # | Layer | Where | Catches | Can be bypassed by |
|---|---|---|---|---|
| 1 | `.gitignore` | repo | `.env`, Xcode user data, local secret files | `git add -f` |
| 2 | **lefthook pre-commit → gitleaks** on staged changes | my Mac | Secrets in any staged file, before a commit exists | `--no-verify`, or hooks not installed |
| 3 | **GitHub secret scanning + push protection** | GitHub (free for public repos) | Known secret formats in pushed commits, even if 2 was skipped | Explicitly allowing it in the GitHub UI |
| 4 | **CI gitleaks job** on push / PR | GitHub Actions | Anything in full history that slipped through | — (reports after the fact) |
| 5 | **Claude Code rules** | `.claude/settings.json` + a hook | Claude reading `.env` (key never enters a transcript); Claude running `git commit --no-verify` | Me, editing the settings |

### What each piece must do (Step 0 in the roadmap; I implement, Claude reviews)

- **`.gitignore`** — ignore `node_modules/`, `dist/`, `.env`, `.env.*` but re-include `!.env.example`; Xcode `xcuserdata/`, `DerivedData/`, `*.xcuserstate`; `.DS_Store`; any `Secrets.xcconfig`.
- **`backend/.env.example`** — every variable from [architecture.md §3](architecture.md#3-configuration) with obviously fake placeholder values (e.g. `ANTHROPIC_API_KEY=replace-me`). Don't write anything that looks like a real key, or gitleaks will flag the example.
- **`lefthook.yml`** — a `pre-commit` command that runs gitleaks on staged changes with redacted output. (gitleaks v8.19+: `gitleaks git --staged`; older versions: `gitleaks protect --staged`. Check `gitleaks version`.)
- **`.github/workflows/gitleaks.yml`** — on `push` and `pull_request`: check out with full history (`fetch-depth: 0`), run gitleaks over the repo.
- **GitHub settings** — Settings → Code security → enable *Secret scanning* and *Push protection*.
- **`.claude/settings.json`**
  - `permissions.deny` for `Read` and `Edit` on the real env files (e.g. `./**/.env`, `./**/.env.local`, `./**/.env.production`). Note: in Claude Code, **deny wins over allow**, so a broad `.env*` deny would also block `.env.example`. Deny the specific real file names instead.
  - A `PreToolUse` hook on `Bash` that runs `.claude/hooks/block-no-verify.sh`, which reads the tool input JSON from stdin and exits with code 2 (block) when the command is a `git commit` containing `--no-verify` or `-n`.

### Verification checklist (end of Step 0)
- [x] Stage a file containing a fake key that matches a known format → commit is **blocked**; delete it.
- [x] `gitleaks git` (full history) → no findings.
- [x] Ask Claude to read `backend/.env` → **denied**.
- [x] Ask Claude to run `git commit --no-verify` → **blocked** by the hook.
- [x] After the first push: GitHub shows secret scanning + push protection **enabled**; the CI job is green.

## 5. If a secret leaks

1. **Revoke / rotate it first**: Anthropic Console → API keys → delete and create a new one (or change `API_TOKEN` in the host + re-paste in the app). Once a public repo has had a secret pushed, assume it has been copied, even if you delete it a minute later.
2. Update the new value in `.env` / host variables; redeploy.
3. Check Console usage for unexpected spend.
4. Only then clean history (`git filter-repo`) if needed. Rewriting history doesn't un-leak anything; rotation does.
5. Add a decision-log entry describing what happened and which guardrail missed it.

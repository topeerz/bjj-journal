#!/usr/bin/env bash
# Claude Code PreToolUse hook (matcher: Bash), wired up in .claude/settings.json.
# Blocks shell commands that would let a commit skip the lefthook pre-commit hook (gitleaks).
#
# Input:  the tool call as JSON on stdin, e.g. {"tool_input":{"command":"git commit -m x"}}
# Output: exit 0 = allow; exit 2 = block (stderr is shown to Claude as the reason).
# Any other exit code counts as a hook error and the command still runs, so no `set -e` here.

cmd=$(jq -r '.tool_input.command // empty' 2>/dev/null)

# Matches against the command text. printf, not echo: echo would swallow a leading "-n".
has() { printf '%s\n' "$cmd" | grep -Eq -- "$1"; }

block() {
  echo "Blocked by .claude/hooks/block-no-verify.sh: $1." >&2
  echo "Never bypass git hooks in this repo. If gitleaks flagged something, remove the secret (docs/security.md); don't skip the check." >&2
  exit 2
}

# Not a git command: nothing to check.
has '(^|[^[:alnum:]_-])git([[:space:]]|$)' || exit 0

# --no-verify skips hooks for commit (and push).
has '--no-verify' && block "--no-verify skips the pre-commit hook"

# -n on git commit, alone or combined with other short flags (-n, -nm, -anm).
if has '(^|[[:space:]])commit([[:space:]]|$)' && has '(^|[[:space:]])-[a-zA-Z]*n[a-zA-Z]*([[:space:]]|$)'; then
  block "-n on git commit is --no-verify"
fi

# LEFTHOOK=0 (or LEFTHOOK_EXCLUDE=...) makes lefthook skip itself without any git flag.
has '(^|[^[:alnum:]_])LEFTHOOK[A-Z_]*=' && block "LEFTHOOK env vars disable or narrow the hook"

# Pointing git at another hooks folder skips lefthook's hooks.
has 'core\.hooksPath' && block "changing core.hooksPath skips the installed hooks"

exit 0

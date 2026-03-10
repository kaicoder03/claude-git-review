#!/bin/sh
# ~/.claude/scripts/pre-commit-review.sh
#
# Reusable Claude Code pre-commit review script.
# Called by project .git/hooks/pre-commit hooks.
#
# Environment variables:
#   CLAUDE_SKIP_REVIEW=1       Skip review entirely (emergency bypass)
#   CLAUDE_REVIEW_WARN_ONLY=1  Run review but never block commit
#   CLAUDE_AUTO_FIX=1          Auto-accept fix prompt (non-interactive mode)
#   CLAUDE_MAX_FIX_ATTEMPTS=3  Override max fix iterations (default: 3)
#   ANTHROPIC_API_KEY          Required for Claude CLI
#
# Usage:
#   pre-commit-review.sh           Run review on staged changes
#   pre-commit-review.sh --install Install hook in current project

SCRIPT_PATH="$HOME/.claude/scripts/pre-commit-review.sh"
MAX_FIX_ATTEMPTS="${CLAUDE_MAX_FIX_ATTEMPTS:-3}"

# ── Install mode ──────────────────────────────────────────────────────────────
if [ "$1" = "--install" ]; then
  if ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo "pre-commit-review: Not inside a git repository." >&2
    exit 1
  fi

  GIT_DIR=$(git rev-parse --git-dir)
  HOOK_TARGET="$GIT_DIR/hooks/pre-commit"

  if [ -f "$HOOK_TARGET" ]; then
    if ! grep -q "pre-commit-review.sh" "$HOOK_TARGET" 2>/dev/null; then
      printf 'pre-commit-review: A pre-commit hook already exists at %s\n  It is not the Claude review hook.\n  Overwrite? [y/N]: ' "$HOOK_TARGET" >&2
      read -r answer </dev/tty
      case "$answer" in
        y|Y) ;;
        *) echo "Aborted." >&2; exit 1 ;;
      esac
    else
      echo "pre-commit-review: Hook already installed at $HOOK_TARGET" >&2
      exit 0
    fi
  fi

  cat > "$HOOK_TARGET" << 'HOOK_EOF'
#!/bin/sh
# Claude Code pre-commit review hook
# Delegates to global script so updates propagate automatically.
GLOBAL_SCRIPT="$HOME/.claude/scripts/pre-commit-review.sh"
if [ ! -f "$GLOBAL_SCRIPT" ]; then
  echo "pre-commit: Claude review script not found at $GLOBAL_SCRIPT — skipping review"
  exit 0
fi
exec "$GLOBAL_SCRIPT"
HOOK_EOF

  chmod +x "$HOOK_TARGET"
  echo "pre-commit-review: Hook installed at $HOOK_TARGET"
  echo "  Bypass with:    CLAUDE_SKIP_REVIEW=1 git commit"
  echo "  Warn-only mode: CLAUDE_REVIEW_WARN_ONLY=1 git commit"
  echo "  Auto-fix mode:  CLAUDE_AUTO_FIX=1 git commit"
  exit 0
fi

# ── Review mode ───────────────────────────────────────────────────────────────

if [ "${CLAUDE_SKIP_REVIEW}" = "1" ]; then
  echo "pre-commit: Claude review skipped (CLAUDE_SKIP_REVIEW=1)" >&2
  exit 0
fi

if ! command -v claude >/dev/null 2>&1; then
  echo "pre-commit: 'claude' CLI not found in PATH — skipping review" >&2
  exit 0
fi

if [ -z "$ANTHROPIC_API_KEY" ]; then
  echo "pre-commit: ANTHROPIC_API_KEY not set — skipping review" >&2
  exit 0
fi

# ── Review prompt ─────────────────────────────────────────────────────────────
REVIEW_PROMPT='You are a senior code reviewer performing a pre-commit security and quality review.

Analyze the following git diff and categorize findings exactly as shown below.

CRITICAL (always block commit — must be fixed):
- Hardcoded secrets, API keys, passwords, tokens, private keys embedded in code or config
- SQL injection, XSS, command injection, path traversal vulnerabilities
- Insecure cryptography, disabled SSL/TLS certificate verification
- Exposed PII or sensitive personal data

HIGH (block commit — fix unless clearly intentional):
- Null/undefined dereferences that will cause runtime crashes
- Swallowed exceptions hiding failures silently
- Race conditions or incorrect async/await usage
- Off-by-one errors in bounds checking

MEDIUM (warn, offer to fix):
- Removed or renamed public API/function surface (breaking changes for callers)
- Missing input validation on user-controlled parameters
- Missing error handling for external calls (network, disk, subprocess)

LOW (advise only, offer to fix):
- Dead or commented-out code blocks
- Obvious N+1 query patterns or unnecessary loops
- Minor style or readability improvements

Output ONLY this exact format — no prose before or after:

=== Claude Pre-Commit Review ===
VERDICT: [PASS|FAIL|WARN]

CRITICAL:
[list each finding as "  - file:line — description" or "  None"]

HIGH:
[list each finding as "  - file:line — description" or "  None"]

MEDIUM:
[list each finding as "  - file:line — description" or "  None"]

LOW:
[list each finding as "  - file:line — description" or "  None"]

SUGGESTED FIXES:
[For CRITICAL and HIGH findings only: list concrete fix for each, e.g. "  - file:line — replace X with Y". Write "  None" if no CRITICAL/HIGH issues.]

Summary: [1-2 sentences on overall quality and what was reviewed]
=================================

VERDICT rules:
  FAIL  — any CRITICAL or HIGH findings present
  WARN  — only MEDIUM findings (no CRITICAL/HIGH)
  PASS  — only LOW or no findings

Here is the diff to review:'

# ── Fix prompt template ───────────────────────────────────────────────────────
build_fix_prompt() {
  printf 'You are fixing code issues identified in a pre-commit review.

The following MEDIUM issues were found in the staged changes:

%s

Instructions:
- Fix each issue listed above by editing the relevant files directly.
- Make minimal, focused changes — only fix what is listed.
- Do not refactor surrounding code or add unrelated improvements.
- After fixing, briefly describe what you changed (1 line per fix).

The files are in the current working directory.' "$1"
}

# ── Main review loop ──────────────────────────────────────────────────────────
ATTEMPT=0

while true; do
  DIFF=$(git diff --staged 2>/dev/null)

  if [ -z "$DIFF" ]; then
    exit 0
  fi

  ATTEMPT=$((ATTEMPT + 1))

  if [ "$ATTEMPT" -gt 1 ]; then
    printf '\npre-commit: Re-running review (attempt %d/%d)...\n' "$ATTEMPT" "$MAX_FIX_ATTEMPTS" >&2
  else
    printf 'pre-commit: Running Claude code review...\n' >&2
  fi

  REVIEW=$(printf '%s\n\n%s' "$REVIEW_PROMPT" "$DIFF" | \
    claude -p --no-session-persistence --tools "" 2>/dev/null)

  if [ -z "$REVIEW" ]; then
    echo "pre-commit: Claude returned no output — allowing commit" >&2
    exit 0
  fi

  printf '\n%s\n\n' "$REVIEW" >&2

  VERDICT=$(printf '%s' "$REVIEW" | grep "^VERDICT:" | sed 's/VERDICT: *//' | tr -d '[:space:]')

  # Warn-only override
  if [ "${CLAUDE_REVIEW_WARN_ONLY}" = "1" ]; then
    echo "pre-commit: Warn-only mode — commit allowed (VERDICT: ${VERDICT:-unknown})" >&2
    exit 0
  fi

  case "$VERDICT" in
    FAIL)
      echo "pre-commit: BLOCKED — critical or high issues found (see SUGGESTED FIXES above)" >&2
      echo "  To bypass: CLAUDE_SKIP_REVIEW=1 git commit" >&2
      exit 1
      ;;

    WARN)
      # Extract MEDIUM findings for the fix prompt
      MEDIUM_FINDINGS=$(printf '%s' "$REVIEW" | \
        awk '/^MEDIUM:/{found=1; next} found && /^[A-Z]+:/{found=0} found && /^  -/{print}')

      if [ -z "$MEDIUM_FINDINGS" ]; then
        exit 0
      fi

      if [ "$ATTEMPT" -ge "$MAX_FIX_ATTEMPTS" ]; then
        echo "pre-commit: Max fix attempts ($MAX_FIX_ATTEMPTS) reached — allowing commit with warnings" >&2
        exit 0
      fi

      # Prompt user (read from /dev/tty since git pipes stdin)
      if [ "${CLAUDE_AUTO_FIX}" = "1" ]; then
        answer="y"
        echo "pre-commit: Auto-fix enabled (CLAUDE_AUTO_FIX=1) — fixing MEDIUM issues..." >&2
      else
        printf 'Fix MEDIUM issues with Claude? [y/N/skip]: ' >&2
        read -r answer </dev/tty
      fi

      case "$answer" in
        y|Y)
          echo "pre-commit: Launching Claude to fix issues..." >&2
          FIX_PROMPT=$(build_fix_prompt "$MEDIUM_FINDINGS")
          printf '%s' "$FIX_PROMPT" | \
            claude -p --no-session-persistence --allowedTools "Edit,Write" >/dev/null 2>&1
          echo "pre-commit: Re-staging modified files..." >&2
          git add -u
          ;;
        skip|SKIP)
          echo "pre-commit: Skipping remaining checks — commit allowed" >&2
          exit 0
          ;;
        *)
          echo "pre-commit: Warnings noted — proceeding with commit" >&2
          exit 0
          ;;
      esac
      ;;

    PASS|"")
      exit 0
      ;;

    *)
      echo "pre-commit: Unrecognized verdict '${VERDICT}' — allowing commit" >&2
      exit 0
      ;;
  esac
done

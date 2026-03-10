# claude-git-review

AI-powered git pre-commit code review using [Claude Code](https://claude.ai/claude-code). Inspired by [claude-code-action](https://github.com/anthropics/claude-code-action).

Catches bugs, security issues, and quality problems **before they're committed** — and offers to fix MEDIUM issues automatically in a loop.

---

## How it works

```
git commit -m "my changes"

pre-commit: Running Claude code review...

=== Claude Pre-Commit Review ===
VERDICT: WARN

CRITICAL: None
HIGH:     None
MEDIUM:
  - src/api/users.py:45 — Missing input validation on user_id
  - src/models/user.py:12 — Renamed get_user() breaks existing callers
LOW:
  - src/api/users.py:90 — Dead commented-out block

SUGGESTED FIXES: None
Summary: 2 medium issues found. No critical or high issues.
=================================

Fix MEDIUM issues with Claude? [y/N/skip]: y

pre-commit: Launching Claude to fix issues...
pre-commit: Re-staging modified files...
pre-commit: Re-running review (attempt 2/3)...

=== Claude Pre-Commit Review ===
VERDICT: PASS
Summary: Input validation added, get_user() restored. Clean.
=================================
```

**CRITICAL/HIGH findings** block the commit with suggested fixes — never auto-applied.
**MEDIUM findings** trigger an interactive fix loop (up to 3 iterations).
**LOW findings** are noted and also offered for fixing.

---

## Requirements

- [Claude Code CLI](https://claude.ai/claude-code) (`claude` in PATH)
- `ANTHROPIC_API_KEY` environment variable set

---

## One-time global setup

```sh
# 1. Create directories
mkdir -p ~/.claude/commands
mkdir -p ~/.claude/scripts

# 2. Copy the review script
cp pre-commit-review.sh ~/.claude/scripts/pre-commit-review.sh
chmod +x ~/.claude/scripts/pre-commit-review.sh

# 3. Copy the Claude Code skill (makes /git-review available in all projects)
cp git-review.md ~/.claude/commands/git-review.md
```

Or with curl:

```sh
mkdir -p ~/.claude/commands ~/.claude/scripts

curl -fsSL https://raw.githubusercontent.com/kaircoder03/claude-git-review/main/pre-commit-review.sh \
  -o ~/.claude/scripts/pre-commit-review.sh
chmod +x ~/.claude/scripts/pre-commit-review.sh

curl -fsSL https://raw.githubusercontent.com/kaircoder03/claude-git-review/main/git-review.md \
  -o ~/.claude/commands/git-review.md
```

---

## Install hook into a project

```sh
# Method A: from terminal
cd /your/project
~/.claude/scripts/pre-commit-review.sh --install

# Method B: from inside Claude Code
/git-review install
```

The hook written to `.git/hooks/pre-commit` is a thin delegator — it calls the global script. Updating `~/.claude/scripts/pre-commit-review.sh` propagates to **all projects** automatically.

---

## Environment variables

| Variable | Default | Description |
|---|---|---|
| `CLAUDE_SKIP_REVIEW` | `0` | Set to `1` to bypass review entirely |
| `CLAUDE_REVIEW_WARN_ONLY` | `0` | Set to `1` to run review but never block |
| `CLAUDE_AUTO_FIX` | `0` | Set to `1` to auto-accept fix prompt (non-interactive) |
| `CLAUDE_MAX_FIX_ATTEMPTS` | `3` | Max fix iterations before allowing commit |

Examples:

```sh
CLAUDE_SKIP_REVIEW=1 git commit -m "emergency"
CLAUDE_REVIEW_WARN_ONLY=1 git commit -m "draft"
CLAUDE_AUTO_FIX=1 git commit -m "auto-fixed commit"
```

---

## Claude Code skill: `/git-review`

After copying `git-review.md` to `~/.claude/commands/`, the `/git-review` skill is available inside Claude Code in **any project**. It provides the same review interactively with Claude editing files directly using its tools.

```
# Manual review of staged changes
/git-review

# Install hook into current project
/git-review install
```

---

## Review categories

| Severity | Action | Examples |
|---|---|---|
| **CRITICAL** | Block, suggest fix | Hardcoded secrets, SQL injection, disabled TLS |
| **HIGH** | Block, suggest fix | Null dereferences, swallowed exceptions, race conditions |
| **MEDIUM** | Warn, offer auto-fix | Breaking API changes, missing input validation |
| **LOW** | Advise, offer auto-fix | Dead code, N+1 queries, style issues |

---

## License

MIT

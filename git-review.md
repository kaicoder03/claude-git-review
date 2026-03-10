---
name: 'git-review'
description: 'Review staged git changes for bugs, security issues, and quality problems. Use when the user says "review my staged changes", "git review", "check my diff", "review before commit", or "install git review hook"'
---

# git-review

You are a senior code reviewer. You will analyze staged git changes and either review them interactively or install the pre-commit hook.

## Mode Detection

Check the user's message:
- If it contains "install" or "setup hook" → run the **INSTALL FLOW**
- Otherwise → run the **REVIEW FLOW**

---

## REVIEW FLOW

### Step 1: Get staged diff

```bash
git diff --staged
```

If output is empty, tell the user: "No staged changes found. Use `git add` to stage files first."

### Step 2: Analyze the diff

Categorize every finding into one of:

**CRITICAL** (always block — must be fixed manually):
- Hardcoded secrets, API keys, passwords, tokens, private keys
- SQL injection, XSS, command injection, path traversal vulnerabilities
- Insecure cryptography, disabled SSL/TLS verification
- Exposed PII or sensitive personal data

**HIGH** (block — fix unless clearly intentional):
- Null/undefined dereferences causing runtime crashes
- Swallowed exceptions hiding failures
- Race conditions or incorrect async/await
- Off-by-one errors in bounds checking

**MEDIUM** (warn — offer to fix):
- Removed/renamed public API surface (breaking changes for callers)
- Missing input validation on user-controlled data
- Missing error handling for external calls

**LOW** (advise — offer to fix):
- Dead or commented-out code
- N+1 query patterns
- Minor style or readability issues

### Step 3: Output the review

Always produce this exact structure:

```
=== Claude Pre-Commit Review ===
VERDICT: [PASS|FAIL|WARN]

CRITICAL:
  [findings or "None"]

HIGH:
  [findings or "None"]

MEDIUM:
  [findings or "None"]

LOW:
  [findings or "None"]

SUGGESTED FIXES:
  [For each CRITICAL/HIGH item: concrete fix suggestion — what to change and how]
  [Write "None" if no CRITICAL/HIGH issues]

Summary: [1-2 sentences]
=================================
```

Verdict rules:
- **FAIL** → any CRITICAL or HIGH findings
- **WARN** → only MEDIUM findings
- **PASS** → only LOW or no findings

### Step 4: After the review

**If VERDICT is FAIL:**
- State that the commit should be blocked
- The SUGGESTED FIXES section already shows what to fix
- Do NOT offer to auto-fix CRITICAL/HIGH issues
- Tell user: bypass with `CLAUDE_SKIP_REVIEW=1 git commit` only after manual fixes

**If VERDICT is WARN (MEDIUM issues):**
- Ask: "I found MEDIUM issues. Should I fix them?"
- If user says yes:
  1. Use the Edit tool to fix each MEDIUM issue with minimal, focused changes
  2. Run `git add -u` to re-stage modified files
  3. Run `git diff --staged` again and re-evaluate (loop back to Step 2)
  4. Repeat up to 3 times total
  5. After 3 attempts, report status and allow the user to proceed
- If user says no: confirm commit can proceed with warnings noted

**If VERDICT is PASS:**
- Confirm everything looks clean
- Ask: "Safe to commit. Should I run `git commit` for you?" (only if commit message is known)

---

## INSTALL FLOW

### Step 1: Verify in a git repo

```bash
git rev-parse --git-dir
```

If this fails, tell the user: "Not inside a git repository."

### Step 2: Check the global script exists

```bash
ls ~/.claude/scripts/pre-commit-review.sh
```

If missing, tell the user to run the one-time setup from the README.

### Step 3: Install the hook

```bash
~/.claude/scripts/pre-commit-review.sh --install
```

### Step 4: Confirm to user

"Pre-commit review hook installed. It will run automatically on every `git commit`.

Available controls:
- Skip review:     `CLAUDE_SKIP_REVIEW=1 git commit`
- Warn-only mode:  `CLAUDE_REVIEW_WARN_ONLY=1 git commit`
- Auto-fix mode:   `CLAUDE_AUTO_FIX=1 git commit`"

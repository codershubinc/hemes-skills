---
name: git-commit-conventions
version: 1.0.0
author: codershubinc
description: >-
  Split working-tree changes across one or more repositories into chronological,
  date-grouped, functionality-scoped Conventional Commits with automated
  multi-repo check/push helpers.
tags:
  - git
  - commits
  - conventional-commits
  - automation
required_toolsets:
  - terminal
---

# Git Commit Conventions (Date & Functionality Split)

Follow this procedure whenever asked to check, generate, split, stage, commit, or push changes in one or more repositories.

## Core Rules
1. **Never bundle unrelated changes into a single catch-all commit.**
2. **Primary grouping = date of modification (`mtime`), Secondary grouping = functionality / feature scope.**
   - Group files from the same calendar date together unless multiple distinct features were built on that same day, in which case split that day's work into logical feature/fix commits ordered chronologically.
   - Commit older dates before newer dates so history reads cleanly in chronological order.
3. **Conventional Commits format:**
   - `<type>(<scope>): <concise imperative summary>`
   - Common types: `feat`, `fix`, `ui`, `refactor`, `perf`, `chore`, `test`, `docs`, `build`.
   - Use clear lowercase scopes (`server`, `network`, `mediahub`, `music`, `lyrics`, `player`, `drive`, `home`, `auth`, `ui`, `branding`, etc.).
4. **Exclude local IDE/tooling noise:**
   - Inspect diffs of files like `.idea/misc.xml`, `.gradle/`, compiled binaries, or scratch dumps before staging; exclude pure local IDE/build churn unless explicitly requested.
5. **Preserve git renames (`git mv` / `R` status):**
   - Stage both old and new paths together when splitting renamed files across commits.

## Automation Script
Use the bundled helper script instead of manually iterating across `~/Github/*`:
- **Check dirty/ahead repos** (prints branch, upstream sync counts, recent commits, and dirty file `mtime`s):
  ```bash
  bash ~/.hermes/skills/git-commit-conventions/scripts/git-repos.sh check --root ~/Github
  ```
- **Push all repos ahead of upstream** (use `--exclude <n1,n2>` for third-party forks, `--include <n1,n2>` for branches without upstream tracking yet, or `--dry-run` to preview):
  ```bash
  bash ~/.hermes/skills/git-commit-conventions/scripts/git-repos.sh push --root ~/Github
  ```

## Workflow
1. **Inspect workspace state & file timestamps:**
   - For multi-repo requests, run `git-repos.sh check --root ~/Github`. For a single repo, run `git status --porcelain=v1 -uall`, inspect file modification times (`mtime`), and check `git log -n 8 --format="%h %ai %s"` to match existing commit style.
   - Inspect ambiguous diffs (`git diff <file>`) before staging.
2. **Plan commits (`generate commits`):**
   - If the user asks to *"generate commits"* (without saying *"commit"*), present the numbered commit plan first (date, commit message, scope summary, exact files) without running `git commit`.
3. **Execute commits (`commit` / `now commit` / `commit and push`):**
   - Reset partial staging cleanly first (`git reset`) unless staged renames must be preserved.
   - For each planned commit in chronological order:
     - `git add -- <files-for-commit>` (including deleted paths cleanly).
     - Commit with `git commit -m "<type>(<scope>): <subject>" -m "<optional body bullets>"`.
     - **Backdate commits to edit date:** When edits in a commit group are from a previous calendar date, pass `--date="<YYYY-MM-DD HH:MM:SS>"` (using that group's modification timestamp) to `git commit`.
4. **Push only when requested (`push`):**
   - Run `git push` (or `git-repos.sh push --root ~/Github`) only when explicitly requested.
5. **Verify:**
   - Report created commit hashes/subjects, any pushed/skipped/failed remotes, and remaining untracked/excluded noise.

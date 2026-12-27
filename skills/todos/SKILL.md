---
name: todos
version: 1.0.1
author: codershubinc
description: Manage personal todos (add, list, complete, update, delete) backed by local JSON storage.
tags:
  - todos
  - tasks
  - productivity
  - json
required_toolsets:
  - terminal
---

# Todos

Use this skill whenever the user wants to add, view, complete, update, or delete todos/tasks.

## Instructions

1. **Run the local helper script** via the terminal tool (storage currently uses a local JSON file at `data/todos.json`):

   - **Add a todo**:
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py add "Buy groceries" --priority high --due 2026-12-10 --tag errands
     ```
   - **List todos** (`--status` can be `pending`, `done`, or `all`; default `pending`. Always pass `--format discord` when replying in Discord or chat):
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py list --status pending --format discord
     ```
   - **Mark a todo done** (accepts full ID or unique ID prefix):
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py done <id>
     ```
   - **Reopen a completed todo**:
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py reopen <id>
     ```
   - **Update a todo**:
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py update <id> --title "New title" --priority medium
     ```
   - **Delete a todo or clear completed ones**:
     ```bash
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py delete <id>
     python3 ~/.hermes/skills/todos/scripts/todo_cli.py clear-done
     ```

2. **Present the output**:
   - When listing todos with `--format discord`, send the formatted Markdown output directly—do **not** dump raw JSON, `createdAt`/`updatedAt` timestamps, or extra boilerplate.
   - For `add`, `done`, `reopen`, `update`, and `delete`, reply with a single clean confirmation line (for example: `Added **Buy groceries** (`a1b2c3d4`, high priority, due 2026-12-10).`).
   - If the script returns an error JSON with a non-zero exit code (for example, ambiguous or missing ID), report the error clearly.

3. **Reference**:
   - Read `references/storage-schema.md` only when you need the `todos.json` schema or storage adapter details.

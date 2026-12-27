#!/usr/bin/env python3
"""Local JSON-backed Todo CLI for Hermes."""

import argparse
from datetime import datetime
import json
import os
from pathlib import Path
import sys
import uuid

VALID_PRIORITIES = ("low", "medium", "high")


def now_iso() -> str:
    """Return current local time as an ISO-8601 string."""
    return datetime.now().astimezone().isoformat(timespec="seconds")


def default_todos_path() -> Path:
    """Return the default path for local todo JSON storage."""
    env_path = os.environ.get("HERMES_TODOS_FILE")
    if env_path:
        return Path(env_path).expanduser()
    return Path(__file__).resolve().parent.parent / "data" / "todos.json"


class LocalJsonStore:
    """Simple JSON-file storage backend (replaceable by an API backend later)."""

    def __init__(self, path: Path) -> None:
        self.path = path

    def load_all(self) -> list:
        if not self.path.exists():
            return []
        try:
            with self.path.open("r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict) and isinstance(data.get("todos"), list):
                return data["todos"]
            return data if isinstance(data, list) else []
        except (OSError, json.JSONDecodeError):
            return []

    def save_all(self, todos: list) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        payload = {"version": 1, "updatedAt": now_iso(), "todos": todos}
        with self.path.open("w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2)

    def resolve_index(self, todos: list, item_id: str) -> int:
        matches = [
            idx
            for idx, item in enumerate(todos)
            if item.get("id", "").startswith(item_id)
        ]
        if not matches:
            raise KeyError(f"No todo found matching ID '{item_id}'")
        if len(matches) > 1:
            raise ValueError(
                f"Ambiguous ID prefix '{item_id}' matched {len(matches)} todos"
            )
        return matches[0]


def build_summary(todos: list) -> dict:
    """Compute counts across all stored todos."""
    pending = sum(1 for t in todos if t.get("status") != "done")
    done = sum(1 for t in todos if t.get("status") == "done")
    high_pending = sum(
        1
        for t in todos
        if t.get("status") != "done" and t.get("priority") == "high"
    )
    return {
        "total": len(todos),
        "pending": pending,
        "done": done,
        "highPriorityPending": high_pending,
    }


def cmd_add(store: LocalJsonStore, args: argparse.Namespace) -> dict:
    todos = store.load_all()
    ts = now_iso()
    todo = {
        "id": uuid.uuid4().hex[:8],
        "title": args.title.strip(),
        "status": "pending",
        "priority": args.priority,
        "due": args.due,
        "tags": sorted(set(args.tag or [])),
        "createdAt": ts,
        "updatedAt": ts,
        "completedAt": None,
    }
    todos.append(todo)
    store.save_all(todos)
    return {"action": "added", "todo": todo, "summary": build_summary(todos)}


def cmd_list(store: LocalJsonStore, args: argparse.Namespace) -> dict:
    todos = store.load_all()
    filtered = []
    for item in todos:
        if args.status != "all" and item.get("status") != args.status:
            continue
        if args.priority and item.get("priority") != args.priority:
            continue
        if args.tag and args.tag not in (item.get("tags") or []):
            continue
        filtered.append(item)

    priority_rank = {"high": 0, "medium": 1, "low": 2}
    filtered.sort(
        key=lambda t: (
            0 if t.get("status") != "done" else 1,
            priority_rank.get(t.get("priority", "medium"), 1),
            t.get("due") or "9999-99-99",
            t.get("createdAt") or "",
        )
    )
    return {
        "summary": build_summary(todos),
        "count": len(filtered),
        "todos": filtered,
    }


def format_discord_list(result: dict) -> str:
    """Render a clean Discord-friendly Markdown todo list."""
    summary = result["summary"]
    items = result["todos"]

    header_parts = [f"{summary['pending']} pending"]
    if summary["highPriorityPending"]:
        header_parts.append(f"{summary['highPriorityPending']} high")
    if summary["done"]:
        header_parts.append(f"{summary['done']} done")

    lines = [f"**Todos** ({' · '.join(header_parts)})"]
    if not items:
        lines.append("_No todos matching this filter._")
        return "\n".join(lines)

    priority_icon = {"high": "🔴", "medium": "🟡", "low": "🟢"}
    lines.append("")
    for item in items:
        is_done = item.get("status") == "done"
        box = "✅" if is_done else "⬜"
        title = item.get("title", "")
        title_fmt = f"~~{title}~~" if is_done else f"**{title}**"
        badge = "" if is_done else f" {priority_icon.get(item.get('priority', 'medium'), '🟡')}"

        extras = [f"`{item.get('id', '')}`"]
        if item.get("due"):
            extras.append(f"due `{item['due']}`")
        if item.get("tags"):
            extras.append(" ".join(f"`#{t}`" for t in item["tags"]))

        lines.append(f"{box}{badge} {title_fmt} · {' · '.join(extras)}")

    return "\n".join(lines)


def cmd_set_status(
    store: LocalJsonStore, item_id: str, new_status: str
) -> dict:
    todos = store.load_all()
    idx = store.resolve_index(todos, item_id)
    ts = now_iso()
    todos[idx]["status"] = new_status
    todos[idx]["updatedAt"] = ts
    todos[idx]["completedAt"] = ts if new_status == "done" else None
    store.save_all(todos)
    return {
        "action": new_status,
        "todo": todos[idx],
        "summary": build_summary(todos),
    }


def cmd_update(store: LocalJsonStore, args: argparse.Namespace) -> dict:
    todos = store.load_all()
    idx = store.resolve_index(todos, args.id)
    item = todos[idx]
    if args.title is not None:
        item["title"] = args.title.strip()
    if args.priority is not None:
        item["priority"] = args.priority
    if args.clear_due:
        item["due"] = None
    elif args.due is not None:
        item["due"] = args.due
    if args.tag is not None:
        item["tags"] = sorted(set(args.tag))
    item["updatedAt"] = now_iso()
    store.save_all(todos)
    return {"action": "updated", "todo": item, "summary": build_summary(todos)}


def cmd_delete(store: LocalJsonStore, item_id: str) -> dict:
    todos = store.load_all()
    idx = store.resolve_index(todos, item_id)
    removed = todos.pop(idx)
    store.save_all(todos)
    return {
        "action": "deleted",
        "todo": removed,
        "summary": build_summary(todos),
    }


def cmd_clear_done(store: LocalJsonStore) -> dict:
    todos = store.load_all()
    remaining = [t for t in todos if t.get("status") != "done"]
    removed_count = len(todos) - len(remaining)
    store.save_all(remaining)
    return {
        "action": "cleared_done",
        "removedCount": removed_count,
        "summary": build_summary(remaining),
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Manage local JSON todos for Hermes."
    )
    parser.add_argument(
        "--file",
        type=Path,
        default=None,
        help="Custom path to todos JSON file (or set HERMES_TODOS_FILE).",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_add = sub.add_parser("add", help="Add a new todo.")
    p_add.add_argument("title", help="Todo title/description.")
    p_add.add_argument(
        "--priority", choices=VALID_PRIORITIES, default="medium"
    )
    p_add.add_argument("--due", default=None, help="Optional due date (YYYY-MM-DD).")
    p_add.add_argument("--tag", action="append", default=None, help="Optional tag (repeatable).")

    p_list = sub.add_parser("list", help="List todos.")
    p_list.add_argument(
        "--status", choices=("pending", "done", "all"), default="pending"
    )
    p_list.add_argument("--priority", choices=VALID_PRIORITIES, default=None)
    p_list.add_argument("--tag", default=None)
    p_list.add_argument(
        "--format",
        choices=("json", "discord"),
        default="json",
        help="Output format (use 'discord' for clean chat-ready Markdown).",
    )

    p_done = sub.add_parser("done", help="Mark a todo as done.")
    p_done.add_argument("id", help="Todo ID or prefix.")

    p_reopen = sub.add_parser("reopen", help="Reopen a completed todo.")
    p_reopen.add_argument("id", help="Todo ID or prefix.")

    p_update = sub.add_parser("update", help="Update an existing todo.")
    p_update.add_argument("id", help="Todo ID or prefix.")
    p_update.add_argument("--title", default=None)
    p_update.add_argument("--priority", choices=VALID_PRIORITIES, default=None)
    p_update.add_argument("--due", default=None)
    p_update.add_argument("--clear-due", action="store_true")
    p_update.add_argument("--tag", action="append", default=None)

    p_delete = sub.add_parser("delete", help="Delete a todo.")
    p_delete.add_argument("id", help="Todo ID or prefix.")

    sub.add_parser("clear-done", help="Remove all completed todos.")
    return parser


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    store = LocalJsonStore(args.file or default_todos_path())

    try:
        if args.command == "add":
            result = cmd_add(store, args)
        elif args.command == "list":
            result = cmd_list(store, args)
            if args.format == "discord":
                print(format_discord_list(result))
                return 0
        elif args.command == "done":
            result = cmd_set_status(store, args.id, "done")
        elif args.command == "reopen":
            result = cmd_set_status(store, args.id, "pending")
        elif args.command == "update":
            result = cmd_update(store, args)
        elif args.command == "delete":
            result = cmd_delete(store, args.id)
        elif args.command == "clear-done":
            result = cmd_clear_done(store)
        else:
            parser.error(f"Unknown command: {args.command}")
            return 2
    except (KeyError, ValueError) as exc:
        print(json.dumps({"error": str(exc)}))
        return 1

    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())

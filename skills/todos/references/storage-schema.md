# Todos Storage Schema & Backend Notes

## Local JSON File (`data/todos.json`)

Default location: `~/.hermes/skills/todos/data/todos.json` (overridable via `HERMES_TODOS_FILE` or `--file`).

```json
{
  "version": 1,
  "updatedAt": "2026-12-06T21:14:48+05:30",
  "todos": [
    {
      "id": "a1b2c3d4",
      "title": "Buy groceries",
      "status": "pending",
      "priority": "high",
      "due": "2026-12-10",
      "tags": ["errands"],
      "createdAt": "2026-12-06T21:14:48+05:30",
      "updatedAt": "2026-12-06T21:14:48+05:30",
      "completedAt": null
    }
  ]
}
```

## Future API Backend Integration

`scripts/todo_cli.py` isolates persistence inside `LocalJsonStore` (`load_all`, `save_all`, `resolve_index`). When adding an external Todo API later, implement an `ApiStore` class with the same methods and select it via configuration/environment variables without changing `SKILL.md` commands.

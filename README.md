# Hermes Skills

A modular collection of self-contained skill packages for **Hermes**, paired with a selective Bash installer so you can provision only the skills you need without cloning the entire repository.

## Repository Structure

```text
.
├── install.sh              # Selective curl-friendly installer
├── manifest.json           # Skill registry (slugs, descriptions, CLI deps)
└── skills/
    └── vscode-marketplace/ # Self-contained skill package
        ├── SKILL.md        # Frontmatter + execution instructions
        ├── scripts/        # Local helper scripts (chmod +x on install)
        └── references/     # On-demand API notes and schemas
```

## Quick Install

Install one or more specific skills directly over `curl`:

```bash
curl -fsSL https://raw.githubusercontent.com/codershubinc/hemes-skills/main/install.sh | bash -s -- vscode-marketplace
```

### Installer Options

| Flag | Description |
| --- | --- |
| `--list`, `-l` | List all available skills in `manifest.json` |
| `--all`, `-a` | Install all skills from the registry |
| `--update`, `-u` | Update already-installed skills (or specified skills) |
| `--remove`, `-r` | Remove specified skill(s) from `~/.hermes/skills/` |
| `--branch`, `-b` | Override the GitHub branch (default: `main`) |
| `--local <dir>` | Install from a local checkout instead of GitHub |

## Included Skills

### `vscode-marketplace`

Queries the VS Code Marketplace gallery API locally via `scripts/fetch_stats.py` and returns a compact JSON summary (`installs`, `version`, `rating`, `ratingCount`, `lastUpdated`) so Hermes doesn't waste context tokens parsing raw HTML pages.

```bash
python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py esbenp.prettier-vscode
python3 ~/.hermes/skills/vscode-marketplace/scripts/fetch_stats.py --search "prettier"
```

## Native Hermes Integration & Runtime Sync

- **Single-file skills** (containing only `SKILL.md` with no `scripts/` folder) can also be installed directly with `hermes skills install <url-or-path>` and refreshed via `hermes skills update`.
- **Bundled skills** (with `scripts/` or OS dependency checks) should be installed via `install.sh`.
- **Runtime sync**: Hermes discovers skills dynamically from `~/.hermes/skills/` on new sessions. For a running Discord/gateway bot, run `hermes gateway restart` to pick up newly installed skills immediately.

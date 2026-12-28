#!/usr/bin/env bash
set -euo pipefail

# Automates multi-repo status inspection (with file mtimes) and targeted pushing
# across a workspace root (default: ~/Github).

usage() {
  cat <<'EOF'
Usage:
  git-repos.sh check [--root <dir>] [--all]
  git-repos.sh push  [--root <dir>] [--dry-run] [--include <n1,n2>] [--exclude <n1,n2>]

Commands:
  check   Inspect git repos under --root, printing dirty files with mtimes,
          ahead/behind status, and recent commit format. Only repos needing
          attention (dirty or ahead) are shown unless --all is passed.
  push    Push repositories that have local commits ahead of upstream (or a
          configured origin without upstream when --include is passed).
EOF
}

CMD="${1:-check}"
if [[ "$CMD" == "-h" || "$CMD" == "--help" ]]; then
  usage
  exit 0
fi
shift || true

ROOT_DIR="${HOME}/Github"
SHOW_ALL=0
DRY_RUN=0
INCLUDE_CSV=""
EXCLUDE_CSV=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      ROOT_DIR="$2"
      shift 2
      ;;
    --all)
      SHOW_ALL=1
      shift
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --include)
      INCLUDE_CSV="$2"
      shift 2
      ;;
    --exclude)
      EXCLUDE_CSV="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

is_included() {
  local name="$1"
  if [[ -n "$EXCLUDE_CSV" && ",$EXCLUDE_CSV," == *",$name,"* ]]; then
    return 1
  fi
  [[ -z "$INCLUDE_CSV" ]] && return 0
  [[ ",$INCLUDE_CSV," == *",$name,"* ]]
}

if [[ "$CMD" == "check" ]]; then
  python3 - "$ROOT_DIR" "$SHOW_ALL" <<'PY'
import datetime, os, subprocess, sys

root = os.path.expanduser(sys.argv[1])
show_all = sys.argv[2] == "1"

if not os.path.isdir(root):
    print(f"Root directory not found: {root}", file=sys.stderr)
    sys.exit(1)

for name in sorted(os.listdir(root)):
    repo = os.path.join(root, name)
    if not os.path.isdir(os.path.join(repo, ".git")):
        continue
    status = subprocess.check_output(
        ["git", "-C", repo, "status", "--porcelain=v1", "-uall"], text=True
    ).rstrip("\n")

    branch = subprocess.run(
        ["git", "-C", repo, "rev-parse", "--abbrev-ref", "HEAD"],
        text=True, capture_output=True
    ).stdout.strip() or "(unborn)"

    upstream = subprocess.run(
        ["git", "-C", repo, "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}"],
        text=True, capture_output=True
    ).stdout.strip()

    remote_url = subprocess.run(
        ["git", "-C", repo, "remote", "get-url", "origin"],
        text=True, capture_output=True
    ).stdout.strip()

    ahead = 0
    behind = 0
    if upstream:
        counts = subprocess.run(
            ["git", "-C", repo, "rev-list", "--left-right", "--count", f"{upstream}...HEAD"],
            text=True, capture_output=True
        ).stdout.strip().split()
        if len(counts) == 2:
            behind, ahead = int(counts[0]), int(counts[1])

    needs_attention = bool(status) or ahead > 0 or behind > 0
    if not needs_attention and not show_all:
        continue

    sync_label = f"upstream={upstream} (ahead={ahead}, behind={behind})" if upstream else f"no-upstream (origin={remote_url or 'none'})"
    print(f"=== {name} [{branch}] {sync_label} ===")

    log = subprocess.run(
        ["git", "-C", repo, "log", "-n", "4", "--format=  %h %ai %s"],
        text=True, capture_output=True
    ).stdout.rstrip("\n")
    if log:
        print(log)

    if status:
        print("  FILES:")
        for line in status.splitlines():
            code = line[:2]
            path = line[3:]
            path_check = path.split(" -> ")[1] if " -> " in path else path
            full = os.path.join(repo, path_check.strip('"'))
            if os.path.exists(full):
                ts = datetime.datetime.fromtimestamp(os.path.getmtime(full)).strftime("%Y-%m-%d %H:%M:%S")
                sz = os.path.getsize(full)
                print(f"    {code} {ts} ({sz}B) {path}")
            else:
                print(f"    {code} DELETED {path}")
PY
  exit 0
fi

if [[ "$CMD" == "push" ]]; then
  pushed=0
  skipped=0
  failed=0

  for repo in "$ROOT_DIR"/*; do
    [[ -d "$repo/.git" ]] || continue
    name="$(basename "$repo")"
    is_included "$name" || continue

    if ! git -C "$repo" rev-parse --verify HEAD >/dev/null 2>&1; then
      continue
    fi

    branch="$(git -C "$repo" rev-parse --abbrev-ref HEAD)"
    remote_url="$(git -C "$repo" remote get-url origin 2>/dev/null || true)"
    upstream="$(git -C "$repo" rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)"

    if [[ -z "$upstream" && -z "$remote_url" ]]; then
      echo "==> $name [$branch]: skipped (no remote)"
      skipped=$((skipped + 1))
      continue
    fi

    if [[ -n "$upstream" ]]; then
      ahead="$(git -C "$repo" rev-list --count "${upstream}..HEAD" 2>/dev/null || echo 0)"
      if [[ "$ahead" -eq 0 ]]; then
        continue
      fi
      echo "==> Pushing $name [$branch] -> $upstream ($ahead commit(s) ahead)"
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "    [dry-run] git -C $repo push"
      elif git -C "$repo" push; then
        pushed=$((pushed + 1))
      else
        echo "    ERROR pushing $name" >&2
        failed=$((failed + 1))
      fi
    elif [[ -n "$INCLUDE_CSV" ]]; then
      echo "==> Pushing $name [$branch] -> origin ($remote_url)"
      if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "    [dry-run] git -C $repo push -u origin $branch"
      elif git -C "$repo" push -u origin "$branch"; then
        pushed=$((pushed + 1))
      else
        echo "    ERROR pushing $name" >&2
        failed=$((failed + 1))
      fi
    else
      echo "==> $name [$branch]: skipped (no upstream tracking branch; remote=$remote_url)"
      skipped=$((skipped + 1))
    fi
  done

  echo ""
  echo "Summary: pushed=$pushed skipped=$skipped failed=$failed"
  [[ "$failed" -eq 0 ]]
  exit $?
fi

echo "Unknown command: $CMD" >&2
usage
exit 1

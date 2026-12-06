#!/usr/bin/env bash
set -euo pipefail

DEFAULT_REPO="codershubinc/hemes-skills"
DEFAULT_BRANCH="main"
HERMES_SKILLS_DIR="${HERMES_SKILLS_DIR:-$HOME/.hermes/skills}"

REPO="${HERMES_SKILLS_REPO:-$DEFAULT_REPO}"
BRANCH="${HERMES_SKILLS_BRANCH:-$DEFAULT_BRANCH}"
LOCAL_DIR=""
ACTION="install"
FORCE=0
TARGETS=()

TMP_DIR=""

cleanup() {
  if [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]]; then
    rm -rf "${TMP_DIR}"
  fi
}
trap cleanup EXIT

log_info() {
  printf '[info] %s\n' "$*"
}

log_warn() {
  printf '[warn] %s\n' "$*" >&2
}

log_err() {
  printf '[error] %s\n' "$*" >&2
}

usage() {
  cat <<'EOF'
Hermes Skills Selective Installer

Usage:
  curl -fsSL https://raw.githubusercontent.com/codershubinc/hemes-skills/main/install.sh | bash -s -- [OPTIONS] [SKILL...]
  ./install.sh [OPTIONS] [SKILL...]

Actions:
  -l, --list              List all available skills from manifest.json
  -a, --all               Install all skills listed in manifest.json
  -u, --update            Update already-installed skills (or only specified skills)
  -r, --remove            Remove specified skill(s) from ~/.hermes/skills/
  -h, --help              Show this help message

Options:
  -b, --branch <branch>   GitHub branch to fetch from (default: main)
      --repo <owner/repo> GitHub repository (default: codershubinc/hemes-skills)
      --local <dir>       Install from a local repository checkout instead of GitHub
  -f, --force             Force reinstall/update even if local version matches manifest

Examples:
  ./install.sh --list
  ./install.sh vscode-marketplace
  ./install.sh --all
  ./install.sh --update
  ./install.sh --remove vscode-marketplace
EOF
}

# ---------------------------------------------------------------------------
# Stage 1: Argument & Flag Parsing
# ---------------------------------------------------------------------------
parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      -l|--list)
        ACTION="list"
        shift
        ;;
      -a|--all)
        ACTION="all"
        shift
        ;;
      -u|--update)
        ACTION="update"
        shift
        ;;
      -r|--remove|--uninstall)
        ACTION="remove"
        shift
        ;;
      -b|--branch)
        [[ $# -lt 2 ]] && { log_err "Missing value for $1"; exit 1; }
        BRANCH="$2"
        shift 2
        ;;
      --repo)
        [[ $# -lt 2 ]] && { log_err "Missing value for $1"; exit 1; }
        REPO="$2"
        shift 2
        ;;
      --local)
        [[ $# -lt 2 ]] && { log_err "Missing value for $1"; exit 1; }
        LOCAL_DIR="$2"
        shift 2
        ;;
      -f|--force)
        FORCE=1
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      --)
        shift
        TARGETS+=("$@")
        break
        ;;
      -*)
        log_err "Unknown option: $1"
        usage >&2
        exit 1
        ;;
      *)
        TARGETS+=("$1")
        shift
        ;;
    esac
  done

  if [[ "$ACTION" == "install" && ${#TARGETS[@]} -eq 0 ]]; then
    log_err "No skills specified. Pass skill names, --all, --list, --update, or --remove."
    usage >&2
    exit 1
  fi

  if [[ "$ACTION" == "remove" && ${#TARGETS[@]} -eq 0 ]]; then
    log_err "--remove requires at least one skill name."
    exit 1
  fi
}

# ---------------------------------------------------------------------------
# Stage 2: Pre-Flight Environment Checks
# ---------------------------------------------------------------------------
check_core_tools() {
  local missing=()
  local required=("python3")

  if [[ -z "$LOCAL_DIR" ]]; then
    required+=("curl" "tar")
  fi

  for cmd in "${required[@]}"; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
      missing+=("$cmd")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    log_err "Missing required system utilities: ${missing[*]}"
    exit 1
  fi
}

ensure_skills_dir() {
  if [[ ! -d "$HERMES_SKILLS_DIR" ]]; then
    log_warn "Skills directory $HERMES_SKILLS_DIR does not exist; creating it."
    mkdir -p "$HERMES_SKILLS_DIR"
  fi
}

load_manifest() {
  local manifest_path="$TMP_DIR/manifest.json"

  if [[ -n "$LOCAL_DIR" ]]; then
    if [[ ! -f "$LOCAL_DIR/manifest.json" ]]; then
      log_err "Local manifest not found: $LOCAL_DIR/manifest.json"
      exit 1
    fi
    cp "$LOCAL_DIR/manifest.json" "$manifest_path"
  else
    local manifest_url="https://raw.githubusercontent.com/${REPO}/${BRANCH}/manifest.json"
    log_info "Fetching registry from ${manifest_url}"
    if ! curl -fsSL "$manifest_url" -o "$manifest_path"; then
      log_err "Failed to download manifest.json from ${manifest_url}"
      exit 1
    fi
  fi
}

list_skills() {
  local manifest_path="$TMP_DIR/manifest.json"
  python3 - "$manifest_path" "$HERMES_SKILLS_DIR" <<'PY'
import json, os, shutil, sys, textwrap

with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)

skills_dir = sys.argv[2]
skills = data.get("skills", {})
if not skills:
    print("No skills registered in manifest.json.")
    sys.exit(0)

use_color = sys.stdout.isatty() and not os.environ.get("NO_COLOR")
BOLD = "\033[1m" if use_color else ""
DIM = "\033[2m" if use_color else ""
CYAN = "\033[36m" if use_color else ""
GREEN = "\033[32m" if use_color else ""
RESET = "\033[0m" if use_color else ""

term_width = shutil.get_terminal_size((80, 24)).columns
wrap_width = max(48, min(term_width - 4, 88))

count = len(skills)
noun = "skill" if count == 1 else "skills"
header = f"Hermes Skills Registry ({count} {noun})"
print(f"\n{BOLD}{header}{RESET}")
print(f"{DIM}{'─' * len(header)}{RESET}\n")

for slug, meta in sorted(skills.items()):
    installed = os.path.isdir(os.path.join(skills_dir, slug))
    badge = f" {GREEN}[installed]{RESET}" if installed else ""
    version = meta.get("version", "").strip()
    ver_tag = f" {DIM}v{version}{RESET}" if version else ""
    author = meta.get("author", "").strip()
    byline = f" {DIM}by {author}{RESET}" if author else ""
    print(f"  {BOLD}{CYAN}{slug}{RESET}{ver_tag}{byline}{badge}")

    desc = meta.get("description", "").strip()
    if desc:
        for line in textwrap.wrap(desc, width=wrap_width):
            print(f"    {line}")

    tags = ", ".join(meta.get("tags", [])) or "none"
    deps = ", ".join(meta.get("dependencies", [])) or "none"
    print(f"    {DIM}tags: {tags}  |  deps: {deps}{RESET}\n")

print(f"{DIM}Install a skill: ./install.sh <skill-name>  |  Install all: ./install.sh --all{RESET}")
PY
}

resolve_targets() {
  local manifest_path="$TMP_DIR/manifest.json"

  if [[ "$ACTION" == "all" ]]; then
    mapfile -t TARGETS < <(python3 - "$manifest_path" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for slug in sorted(data.get("skills", {}).keys()):
    print(slug)
PY
)
  elif [[ "$ACTION" == "update" && ${#TARGETS[@]} -eq 0 ]]; then
    for dir in "$HERMES_SKILLS_DIR"/*/; do
      [[ -d "$dir" ]] || continue
      local name
      name="$(basename "$dir")"
      if python3 - "$manifest_path" "$name" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
sys.exit(0 if sys.argv[2] in data.get("skills", {}) else 1)
PY
      then
        TARGETS+=("$name")
      fi
    done

    if [[ ${#TARGETS[@]} -eq 0 ]]; then
      log_info "No installed skills from this registry found in $HERMES_SKILLS_DIR."
      exit 0
    fi
  fi

  # Validate every requested skill slug exists in manifest.json
  local invalid=()
  for slug in "${TARGETS[@]}"; do
    if ! python3 - "$manifest_path" "$slug" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
sys.exit(0 if sys.argv[2] in data.get("skills", {}) else 1)
PY
    then
      invalid+=("$slug")
    fi
  done

  if [[ ${#invalid[@]} -gt 0 ]]; then
    log_err "Unknown skill(s): ${invalid[*]}. Run with --list to see available skills."
    exit 1
  fi
}

filter_outdated_targets() {
  if [[ "$FORCE" -eq 1 ]]; then
    return
  fi

  local manifest_path="$TMP_DIR/manifest.json"
  local outdated=()

  while IFS='|' read -r status slug local_ver remote_ver; do
    if [[ "$status" == "UP_TO_DATE" ]]; then
      log_info "Skill '$slug' is already up to date (v${remote_ver})."
    else
      log_info "Update available for '$slug': ${local_ver} -> ${remote_ver}"
      outdated+=("$slug")
    fi
  done < <(python3 - "$manifest_path" "$HERMES_SKILLS_DIR" "${TARGETS[@]}" <<'PY'
import json, os, re, sys

manifest_path = sys.argv[1]
skills_dir = sys.argv[2]
targets = sys.argv[3:]

with open(manifest_path, "r", encoding="utf-8") as f:
    manifest = json.load(f)

def read_local_version(skill_dir: str) -> str:
    skill_md = os.path.join(skill_dir, "SKILL.md")
    if not os.path.isfile(skill_md):
        return ""
    with open(skill_md, "r", encoding="utf-8") as f:
        text = f.read(4096)
    m = re.match(r"^---\s*\n(.*?)\n---", text, re.DOTALL)
    if not m:
        return ""
    for line in m.group(1).splitlines():
        kv = re.match(r"^\s*version\s*:\s*['\"]?([^'\"#\s]+)['\"]?", line)
        if kv:
            return kv.group(1).strip()
    return ""

skills = manifest.get("skills", {})
for slug in targets:
    remote_ver = str(skills.get(slug, {}).get("version", "")).strip()
    local_ver = read_local_version(os.path.join(skills_dir, slug))
    if remote_ver and local_ver == remote_ver:
        print(f"UP_TO_DATE|{slug}|{local_ver}|{remote_ver}")
    else:
        print(f"OUTDATED|{slug}|{local_ver or 'unknown'}|{remote_ver or 'unknown'}")
PY
)

  TARGETS=("${outdated[@]}")
  if [[ ${#TARGETS[@]} -eq 0 ]]; then
    log_info "All checked skills are already up to date. Nothing to download."
    exit 0
  fi
}

check_skill_dependencies() {
  local manifest_path="$TMP_DIR/manifest.json"
  local missing_deps=()

  for slug in "${TARGETS[@]}"; do
    while IFS= read -r dep; do
      [[ -z "$dep" ]] && continue
      if ! command -v "$dep" >/dev/null 2>&1; then
        missing_deps+=("${slug}:${dep}")
      fi
    done < <(python3 - "$manifest_path" "$slug" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for dep in data.get("skills", {}).get(sys.argv[2], {}).get("dependencies", []):
    print(dep)
PY
)
  done

  if [[ ${#missing_deps[@]} -gt 0 ]]; then
    log_warn "Missing skill CLI dependencies: ${missing_deps[*]}"
    log_warn "Skills will still be installed, but those CLI tools must be installed before use."
  fi
}

# ---------------------------------------------------------------------------
# Stage 3: Targeted Fetching (No Full Clone Needed)
# ---------------------------------------------------------------------------
fetch_targets() {
  local stage_dir="$TMP_DIR/staged"
  mkdir -p "$stage_dir"

  if [[ -n "$LOCAL_DIR" ]]; then
    for slug in "${TARGETS[@]}"; do
      local src="$LOCAL_DIR/skills/$slug"
      if [[ ! -d "$src" ]]; then
        log_err "Skill directory missing in local repo: $src"
        exit 1
      fi
      cp -R "$src" "$stage_dir/$slug"
    done
    return
  fi

  local tarball_url="https://github.com/${REPO}/archive/refs/heads/${BRANCH}.tar.gz"
  local tarball_path="$TMP_DIR/repo.tar.gz"
  local repo_name="${REPO##*/}"
  local prefix="${repo_name}-${BRANCH}"

  log_info "Downloading targeted archive from ${tarball_url}"
  if ! curl -fsSL "$tarball_url" -o "$tarball_path"; then
    log_err "Failed to download repository archive from ${tarball_url}"
    exit 1
  fi

  local extract_paths=()
  for slug in "${TARGETS[@]}"; do
    extract_paths+=("${prefix}/skills/${slug}")
  done

  tar -xzf "$tarball_path" -C "$TMP_DIR" "${extract_paths[@]}"

  for slug in "${TARGETS[@]}"; do
    local extracted="${TMP_DIR}/${prefix}/skills/${slug}"
    if [[ ! -d "$extracted" ]]; then
      log_err "Expected skill directory not found in archive: skills/${slug}"
      exit 1
    fi
    mv "$extracted" "$stage_dir/$slug"
  done
}

# ---------------------------------------------------------------------------
# Stage 4: Installation & Permissioning
# ---------------------------------------------------------------------------
install_targets() {
  local stage_dir="$TMP_DIR/staged"

  for slug in "${TARGETS[@]}"; do
    local dest="$HERMES_SKILLS_DIR/$slug"
    rm -rf "$dest"
    cp -R "$stage_dir/$slug" "$dest"

    if [[ -d "$dest/scripts" ]]; then
      find "$dest/scripts" -type f -exec chmod +x {} +
    fi

    log_info "Installed skill '$slug' -> $dest"
  done

  log_info "Done. Hermes discovers skills automatically on new sessions (or run 'hermes gateway restart' for active bots)."
}

remove_targets() {
  ensure_skills_dir
  for slug in "${TARGETS[@]}"; do
    local dest="$HERMES_SKILLS_DIR/$slug"
    if [[ -d "$dest" ]]; then
      rm -rf "$dest"
      log_info "Removed skill '$slug' from $HERMES_SKILLS_DIR"
    else
      log_warn "Skill '$slug' is not installed in $HERMES_SKILLS_DIR"
    fi
  done
}

main() {
  parse_args "$@"

  if [[ "$ACTION" == "remove" ]]; then
    remove_targets
    exit 0
  fi

  check_core_tools
  TMP_DIR="$(mktemp -d /tmp/hermes-skills.XXXXXX)"
  load_manifest

  if [[ "$ACTION" == "list" ]]; then
    list_skills
    exit 0
  fi

  ensure_skills_dir
  resolve_targets
  if [[ "$ACTION" == "update" ]]; then
    filter_outdated_targets
  fi
  check_skill_dependencies
  fetch_targets
  install_targets
}

main "$@"

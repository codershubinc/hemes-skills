#!/usr/bin/env bash
set -euo pipefail

DEFAULT_REPO="codershubinc/hemes-skills"
DEFAULT_BRANCH="main"
HERMES_SKILLS_DIR="${HERMES_SKILLS_DIR:-$HOME/.hermes/skills}"

REPO="${HERMES_SKILLS_REPO:-$DEFAULT_REPO}"
BRANCH="${HERMES_SKILLS_BRANCH:-$DEFAULT_BRANCH}"
LOCAL_DIR=""
ACTION="install"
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
  python3 - "$manifest_path" <<'PY'
import json, sys

with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)

skills = data.get("skills", {})
if not skills:
    print("No skills registered in manifest.json.")
    sys.exit(0)

print("Available skills:")
for slug, meta in sorted(skills.items()):
    desc = meta.get("description", "")
    deps = ", ".join(meta.get("dependencies", [])) or "none"
    print(f"  - {slug}: {desc} (deps: {deps})")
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
  check_skill_dependencies
  fetch_targets
  install_targets
}

main "$@"

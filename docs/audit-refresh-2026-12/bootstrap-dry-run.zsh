#!/usr/bin/env zsh
# bootstrap-dry-run.zsh — Isolated, zero-side-effect dry-run entrypoint prototype
# for baggiponte/dotfiles.
#
# Guarantees:
#   - NEVER modifies the repo, $HOME, /Applications, /opt/homebrew, ~/.local,
#     macOS defaults, LaunchAgents, or git state.
#   - Forces MISE_SELF_UPDATE_AUTO=0, MISE_TOOL_UPDATE_GLOBAL_AUTO=0, MISE_YES=0,
#     HOMEBREW_NO_AUTO_UPDATE=1, HOMEBREW_NO_ENV_HINTS=1.
#   - NEVER reads secret/credential files (checks only git-status presence).
#   - Writes ONLY inside the explicit --sandbox directory.
#
# Usage:
#   zsh bootstrap-dry-run.zsh --repo /Users/baggiponte/.config --sandbox <dir>

set -euo pipefail

export MISE_SELF_UPDATE_AUTO=0
export MISE_TOOL_UPDATE_GLOBAL_AUTO=0
export MISE_YES=0
export HOMEBREW_NO_AUTO_UPDATE=1
export HOMEBREW_NO_ENV_HINTS=1

REPO=""
SANDBOX=""
PASS_LABEL=""

usage() {
  print -u2 "Usage: $0 --repo <dotfiles-repo> --sandbox <sandbox-dir> [--pass <label>]"
  exit 2
}

while (( $# > 0 )); do
  case "$1" in
    --repo)
      [[ $# -ge 2 ]] || usage
      REPO="$2"
      shift 2
      ;;
    --sandbox)
      [[ $# -ge 2 ]] || usage
      SANDBOX="$2"
      shift 2
      ;;
    --pass)
      [[ $# -ge 2 ]] || usage
      PASS_LABEL="$2"
      shift 2
      ;;
    -h|--help)
      usage
      ;;
    *)
      print -u2 "Unknown argument: $1"
      usage
      ;;
  esac
done

[[ -n "$REPO" && -n "$SANDBOX" ]] || usage
[[ -d "$REPO/.git" ]] || { print -u2 "ERROR: --repo is not a git repository: $REPO"; exit 1; }

# Guardrail: refuse if --sandbox points inside $REPO or equals $HOME
REPO_REAL="$(cd "$REPO" && pwd -P)"
HOME_REAL="$(cd "$HOME" && pwd -P)"
mkdir -p "$SANDBOX"
SANDBOX_REAL="$(cd "$SANDBOX" && pwd -P)"

if [[ "$SANDBOX_REAL" == "$HOME_REAL" || "$SANDBOX_REAL" == "$REPO_REAL" || "$SANDBOX_REAL" == "$REPO_REAL"/* ]]; then
  print -u2 "ERROR: --sandbox ($SANDBOX_REAL) must NOT be \$HOME or inside --repo ($REPO_REAL)"
  exit 1
fi

MISE_BIN="${MISE_BIN:-$HOME/.local/bin/mise}"
if [[ ! -x "$MISE_BIN" ]]; then
  MISE_BIN="$(command -v mise || true)"
fi

PASS_TAG="${PASS_LABEL:+ [$PASS_LABEL]}"
WARN_COUNT=0
FAIL_COUNT=0

section() {
  print ""
  print "========================================================================"
  print "[$1] $2${PASS_TAG}"
  print "========================================================================"
}

ok()   { print "  [OK]   $*"; }
warn() { print "  [WARN] $*"; WARN_COUNT=$(( WARN_COUNT + 1 )); }
fail() { print "  [FAIL] $*"; FAIL_COUNT=$(( FAIL_COUNT + 1 )); }
info() { print "  [INFO] $*"; }

# ----------------------------------------------------------------------------
# Stage 1: Preflight environment & version check (read-only)
# ----------------------------------------------------------------------------
section "1/5" "Preflight Environment & Versions (Read-Only)"

info "Timestamp (UTC): $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
info "macOS:           $(sw_vers -productName) $(sw_vers -productVersion) ($(sw_vers -buildVersion)) / $(uname -m)"
info "Repo:            $REPO_REAL"
info "Sandbox:         $SANDBOX_REAL"

if xcode-select -p >/dev/null 2>&1 && [[ -x /Library/Developer/CommandLineTools/usr/bin/git ]]; then
  ok "Xcode CLT installed: $(xcode-select -p)"
else
  warn "Xcode CLT missing or incomplete"
fi

if command -v brew >/dev/null 2>&1; then
  ok "Homebrew: $(brew --version | head -n1) (prefix: $(brew --prefix))"
else
  fail "Homebrew not found on PATH"
fi

if [[ -n "$MISE_BIN" && -x "$MISE_BIN" ]]; then
  MISE_VER="$("$MISE_BIN" --version 2>/dev/null | tail -n1)"
  ok "mise: $MISE_VER ($MISE_BIN)"
else
  fail "mise not found"
fi

if command -v uv >/dev/null 2>&1; then
  ok "uv: $(uv --version)"
else
  warn "uv not found on PATH"
fi

GIT_BRANCH_LINE="$(git -C "$REPO_REAL" status -sb | head -n1)"
GIT_PORCELAIN="$(git -C "$REPO_REAL" status --porcelain=v1)"
MODIFIED_COUNT="$(print -r -- "$GIT_PORCELAIN" | grep -cE '^ ?[MADRCU]|^[MADRCU]' || true)"
UNTRACKED_COUNT="$(print -r -- "$GIT_PORCELAIN" | grep -cE '^\?\?' || true)"
info "Git branch: $GIT_BRANCH_LINE"
if [[ "$GIT_BRANCH_LINE" == *"[ahead "* || "$GIT_BRANCH_LINE" == *"[behind "* ]]; then
  warn "Git branch has remote divergence: $GIT_BRANCH_LINE"
else
  ok "Git branch in sync with upstream"
fi
if (( MODIFIED_COUNT > 0 || UNTRACKED_COUNT > 0 )); then
  warn "Working tree dirty: $MODIFIED_COUNT tracked modification(s), $UNTRACKED_COUNT untracked path(s)"
else
  ok "Working tree clean"
fi

# ----------------------------------------------------------------------------
# Stage 2: Policy guardrails check (read-only; NEVER reads secret files)
# ----------------------------------------------------------------------------
section "2/5" "Policy Guardrails Check (Read-Only)"

MISE_CFG="$REPO_REAL/mise/config.toml"
if [[ -f "$MISE_CFG" ]]; then
  # 2a. agy (antigravity-cli) policy check
  AGY_LINE="$(grep -E '^[[:space:]]*antigravity-cli[[:space:]]*=' "$MISE_CFG" || true)"
  if [[ -n "$AGY_LINE" ]] \
     && [[ "$AGY_LINE" == *'version = "latest"'* ]] \
     && [[ "$AGY_LINE" == *'minimum_release_age = "1d"'* ]] \
     && [[ "$AGY_LINE" == *'auto_update = true'* ]]; then
    ok "antigravity-cli policy matches (latest, minimum_release_age=\"1d\", auto_update=true)"
  else
    fail "antigravity-cli policy mismatch in mise/config.toml: ${AGY_LINE:-<missing>}"
  fi

  # 2b. uv Python isolation: no python key in [tools]
  # Extract only [tools] section lines up to next [section]
  TOOLS_BLOCK="$(awk '/^\[tools\]/{f=1;next} /^\[/{f=0} f{print}' "$MISE_CFG")"
  if print -r -- "$TOOLS_BLOCK" | grep -qE '^[[:space:]]*"?python"?[[:space:]]*='; then
    fail "Python declared in mise [tools]! Violates uv-only Python policy."
  else
    ok "uv Python isolation: no python tool declared in mise [tools]"
  fi
else
  fail "Missing $MISE_CFG"
fi

if [[ -f "$REPO_REAL/uv/uv.toml" ]]; then
  if grep -qE 'python-preference[[:space:]]*=[[:space:]]*"only-managed"' "$REPO_REAL/uv/uv.toml"; then
    ok "uv/uv.toml enforces python-preference = \"only-managed\""
  else
    warn "uv/uv.toml does not set python-preference = \"only-managed\""
  fi
fi

# 2c. .zlogin exclusive agy-shim guard
ZLOGIN_FILE="$REPO_REAL/zsh/.zlogin"
if [[ -f "$ZLOGIN_FILE" ]]; then
  if grep -qF '$HOME/.local/share/mise/agy-shim' "$ZLOGIN_FILE" && ! grep -qF 'mise/shims' "$ZLOGIN_FILE"; then
    ok "zsh/.zlogin guards exclusive agy-shim prepend"
  else
    fail "zsh/.zlogin does not match expected exclusive agy-shim guard"
  fi
  if print -r -- "$GIT_PORCELAIN" | grep -qx '?? zsh/.zlogin'; then
    warn "zsh/.zlogin is currently UNTRACKED in git (will be lost on fresh clone unless committed)"
  else
    ok "zsh/.zlogin is tracked in git"
  fi
else
  fail "Missing $ZLOGIN_FILE"
fi

# 2d. Untracked secret-risk path detection (presence ONLY; NEVER read contents!)
SECRET_PATTERNS=('.npmrc' 'gcloud/' '.env' 'credentials' 'secrets' 'id_rsa' 'id_ed25519')
SECRET_HITS=()
while IFS= read -r status_line; do
  [[ "$status_line" == '?? '* ]] || continue
  rel="${status_line#\?\? }"
  for pat in "${SECRET_PATTERNS[@]}"; do
    if [[ "$rel" == "$pat" || "$rel" == *"$pat"* ]]; then
      SECRET_HITS+=("$rel")
      break
    fi
  done
done <<< "$GIT_PORCELAIN"

if (( ${#SECRET_HITS[@]} > 0 )); then
  warn "Untracked secret-risk path(s) inside git repo (NOT read): ${(j:, :)SECRET_HITS}"
else
  ok "No untracked secret-risk paths detected in git status"
fi

# ----------------------------------------------------------------------------
# Stage 3: Isolated dotfiles link simulation in $SANDBOX_HOME (idempotent)
# ----------------------------------------------------------------------------
section "3/5" "Isolated Dotfiles Link Simulation in \$SANDBOX_HOME"

SANDBOX_HOME="$SANDBOX_REAL/home"
mkdir -p "$SANDBOX_HOME"

CREATED=0
UPDATED=0
UNCHANGED=0

ensure_symlink() {
  local target="$1"
  local link_path="$2"
  mkdir -p "${link_path:h}"
  if [[ -L "$link_path" ]]; then
    local current
    current="$(readlink "$link_path")"
    if [[ "$current" == "$target" ]]; then
      UNCHANGED=$(( UNCHANGED + 1 ))
      return 0
    fi
    ln -sfn "$target" "$link_path"
    UPDATED=$(( UPDATED + 1 ))
  elif [[ -e "$link_path" ]]; then
    rm -rf "$link_path"
    ln -sfn "$target" "$link_path"
    UPDATED=$(( UPDATED + 1 ))
  else
    ln -sfn "$target" "$link_path"
    CREATED=$(( CREATED + 1 ))
  fi
}

ensure_file_content() {
  local file_path="$1"
  local expected="$2"
  mkdir -p "${file_path:h}"
  if [[ -f "$file_path" ]]; then
    local current
    current="$(cat "$file_path")"
    if [[ "$current" == "$expected" ]]; then
      UNCHANGED=$(( UNCHANGED + 1 ))
      return 0
    fi
    print -r -- "$expected" > "$file_path"
    UPDATED=$(( UPDATED + 1 ))
  else
    print -r -- "$expected" > "$file_path"
    CREATED=$(( CREATED + 1 ))
  fi
}

# 3a. .gitconfig & icloud
ensure_symlink "$REPO_REAL/.gitconfig" "$SANDBOX_HOME/.gitconfig"
ensure_symlink "$HOME/Library/Mobile Documents/com~apple~CloudDocs/" "$SANDBOX_HOME/icloud"

# 3b. scripts/* -> $SANDBOX_HOME/.local/bin/* (excluding *.md and directories)
SCRIPT_COUNT=0
LIVE_MISSING_SCRIPTS=()
LIVE_WRONG_SCRIPTS=()
for script in "$REPO_REAL/scripts"/*(N); do
  name="${script:t}"
  [[ "$name" == *.md ]] && continue
  [[ -d "$script" ]] && continue
  SCRIPT_COUNT=$(( SCRIPT_COUNT + 1 ))
  ensure_symlink "$script" "$SANDBOX_HOME/.local/bin/$name"

  # Read-only drift check against real $HOME/.local/bin
  if [[ ! -L "$HOME/.local/bin/$name" && ! -e "$HOME/.local/bin/$name" ]]; then
    LIVE_MISSING_SCRIPTS+=("$name")
  elif [[ -L "$HOME/.local/bin/$name" ]]; then
    live_tgt="$(readlink "$HOME/.local/bin/$name")"
    if [[ "$live_tgt" != "$script" ]]; then
      LIVE_WRONG_SCRIPTS+=("$name -> $live_tgt")
    fi
  else
    LIVE_WRONG_SCRIPTS+=("$name (non-symlink file)")
  fi
done

# 3c. coordinator-instructions.md harness targets in $SANDBOX_HOME
COORD_SRC="$REPO_REAL/coordinator-instructions.md"
if [[ -f "$COORD_SRC" ]]; then
  ensure_file_content "$SANDBOX_HOME/.claude/CLAUDE.md" "@~/.config/coordinator-instructions.md"
  ensure_symlink "$COORD_SRC" "$SANDBOX_HOME/.copilot/instructions/coordinator.instructions.md"
  ensure_file_content "$SANDBOX_HOME/.gemini/config/plugins/coordinator/plugin.json" '{"name": "coordinator"}'
  ensure_symlink "$COORD_SRC" "$SANDBOX_HOME/.gemini/config/plugins/coordinator/rules/AGENTS.md"
else
  warn "Missing $COORD_SRC; skipped coordinator-instructions targets"
fi

# 3d. agy-shim/agy inside $SANDBOX_HOME (mirroring exclusive login-shell shim)
ensure_symlink "$SANDBOX_HOME/.local/share/mise/shims/agy" "$SANDBOX_HOME/.local/share/mise/agy-shim/agy"

info "Sandbox actions: created=$CREATED, updated=$UPDATED, unchanged=$UNCHANGED (scripts simulated=$SCRIPT_COUNT)"
if (( CREATED == 0 && UPDATED == 0 )); then
  ok "Idempotency confirmed: 0 changes in \$SANDBOX_HOME ($UNCHANGED unchanged)"
else
  info "Converged \$SANDBOX_HOME with $(( CREATED + UPDATED )) change(s)"
fi

# Live drift checks (read-only)
if (( ${#LIVE_MISSING_SCRIPTS[@]} > 0 )); then
  warn "Live ~/.local/bin drift — missing script symlink(s): ${(j:, :)LIVE_MISSING_SCRIPTS}"
else
  ok "Live ~/.local/bin has symlinks for all $SCRIPT_COUNT scripts"
fi
if (( ${#LIVE_WRONG_SCRIPTS[@]} > 0 )); then
  warn "Live ~/.local/bin drift — mismatched target(s): ${(j:, :)LIVE_WRONG_SCRIPTS}"
fi
if [[ -L "$HOME/.local/share/mise/agy-shim/agy" ]]; then
  ok "Live agy-shim present: ~/.local/share/mise/agy-shim/agy -> $(readlink "$HOME/.local/share/mise/agy-shim/agy")"
else
  warn "Live ~/.local/share/mise/agy-shim/agy missing or not a symlink"
fi

# ----------------------------------------------------------------------------
# Stage 4: Package & drift dry-run (read-only)
# ----------------------------------------------------------------------------
section "4/5" "Package & Drift Dry-Run (Read-Only)"

BREWFILE="$REPO_REAL/Brewfile"
if command -v brew >/dev/null 2>&1 && [[ -f "$BREWFILE" ]]; then
  if BREW_CHECK_OUT="$(brew bundle check --file="$BREWFILE" --no-upgrade --verbose 2>&1)"; then
    ok "brew bundle check: satisfied ($(print -r -- "$BREW_CHECK_OUT" | tail -n1))"
  else
    warn "brew bundle check reported missing/unsatisfied dependencies:"
    print -r -- "$BREW_CHECK_OUT" | sed 's/^/         /'
  fi

  # HEAD:Brewfile vs working-tree Brewfile
  HEAD_BREW_COUNT="$(git -C "$REPO_REAL" show HEAD:Brewfile | grep -cE '^brew "' || true)"
  WT_BREW_COUNT="$(grep -cE '^brew "' "$BREWFILE" || true)"
  HEAD_CASK_COUNT="$(git -C "$REPO_REAL" show HEAD:Brewfile | grep -cE '^cask "' || true)"
  WT_CASK_COUNT="$(grep -cE '^cask "' "$BREWFILE" || true)"
  HEAD_TAP_COUNT="$(git -C "$REPO_REAL" show HEAD:Brewfile | grep -cE '^tap "' || true)"
  WT_TAP_COUNT="$(grep -cE '^tap "' "$BREWFILE" || true)"
  HEAD_UV_COUNT="$(git -C "$REPO_REAL" show HEAD:Brewfile | grep -cE '^uv "' || true)"
  WT_UV_COUNT="$(grep -cE '^uv "' "$BREWFILE" || true)"
  info "Brewfile HEAD -> working tree: brew $HEAD_BREW_COUNT->$WT_BREW_COUNT, cask $HEAD_CASK_COUNT->$WT_CASK_COUNT, tap $HEAD_TAP_COUNT->$WT_TAP_COUNT, uv $HEAD_UV_COUNT->$WT_UV_COUNT"

  # Compare working-tree Brewfile formulae against `brew leaves` (non-leaf bloat)
  BREW_LEAVES_LIST="$(brew leaves 2>/dev/null | sort -u)"
  BREW_ALL_LIST="$(brew list --full-name --formula 2>/dev/null | sort -u)"
  BREWFILE_FORMULAE="$(sed -nE 's/^brew "([^"]+)".*/\1/p' "$BREWFILE" | sort -u)"

  LEAVES_TOTAL="$(print -r -- "$BREW_LEAVES_LIST" | grep -c . || true)"
  ALL_FORMULAE_TOTAL="$(print -r -- "$BREW_ALL_LIST" | grep -c . || true)"
  NON_LEAF_BLOAT="$(comm -23 <(print -r -- "$BREWFILE_FORMULAE") <(print -r -- "$BREW_LEAVES_LIST") | comm -12 - <(print -r -- "$BREW_ALL_LIST") | grep -c . || true)"
  UNDECLARED_LEAVES="$(comm -23 <(print -r -- "$BREW_LEAVES_LIST") <(print -r -- "$BREWFILE_FORMULAE") | grep -c . || true)"
  info "Homebrew formulae: installed=$ALL_FORMULAE_TOTAL, leaves=$LEAVES_TOTAL, Brewfile=$WT_BREW_COUNT"
  if (( NON_LEAF_BLOAT > 0 )); then
    warn "Brewfile non-leaf bloat: $NON_LEAF_BLOAT installed Brewfile formula(e) are dependencies of other formulae (not in \`brew leaves\`)"
  else
    ok "Brewfile has 0 non-leaf dependency bloat"
  fi
  if (( UNDECLARED_LEAVES > 0 )); then
    warn "Undeclared brew leaves: $UNDECLARED_LEAVES leaf formula(e) installed locally but absent from Brewfile"
  else
    ok "All installed brew leaves are declared in Brewfile"
  fi
fi

# mise ls missing / orphan summary (with auto-update strictly disabled)
if [[ -n "$MISE_BIN" && -x "$MISE_BIN" ]]; then
  MISE_LS_OUT="$("$MISE_BIN" --cd "$HOME" ls 2>&1 || true)"
  MISE_MISSING_OUT="$("$MISE_BIN" --cd "$HOME" ls --missing 2>&1 || true)"
  MISSING_TOOLS="$(print -r -- "$MISE_MISSING_OUT" | awk '$1 != "" && $1 != "Tool" {print $1"@"$2}' || true)"
  # Rows with no Source column (only 2 fields: tool + version, not "(pruned ...)" or "(missing)")
  ORPHAN_TOOLS="$(print -r -- "$MISE_LS_OUT" | awk '$1 != "" && $1 != "Tool" && NF==2 {print $1"@"$2}' || true)"
  PRUNED_PENDING="$(print -r -- "$MISE_LS_OUT" | grep -c '(pruned in ' || true)"

  if [[ -n "$MISSING_TOOLS" ]]; then
    warn "mise missing tool(s): ${(j:, :)${(f)MISSING_TOOLS}}"
  else
    ok "mise: 0 missing configured tools"
  fi
  if [[ -n "$ORPHAN_TOOLS" ]]; then
    ORPHAN_COUNT="$(print -r -- "$ORPHAN_TOOLS" | grep -c . || true)"
    warn "mise unconfigured/orphan tool(s) ($ORPHAN_COUNT): ${(j:, :)${(f)ORPHAN_TOOLS}}"
  else
    ok "mise: 0 orphan tools"
  fi
  info "mise versions pending auto-prune: $PRUNED_PENDING"
fi

# ----------------------------------------------------------------------------
# Stage 5: macos-defaults dry-run (read-only)
# ----------------------------------------------------------------------------
section "5/5" "macOS Defaults Dry-Run (mise bootstrap --only macos-defaults --dry-run)"

if [[ -n "$MISE_BIN" && -x "$MISE_BIN" ]]; then
  MACOS_DRY_OUT="$("$MISE_BIN" --cd "$HOME" bootstrap --only macos-defaults --dry-run 2>&1)"
  print -r -- "$MACOS_DRY_OUT" | sed 's/^/  /'
  DIFF_LINES="$(print -r -- "$MACOS_DRY_OUT" | grep -cE '^defaults write ' || true)"
  if (( DIFF_LINES == 0 )); then
    ok "macOS defaults converged (0 diffs)"
  else
    warn "macOS defaults dry-run shows $DIFF_LINES pending \`defaults write\` change(s)"
  fi
else
  fail "Cannot run macos-defaults dry-run: mise not found"
fi

# ----------------------------------------------------------------------------
# Summary
# ----------------------------------------------------------------------------
print ""
print "========================================================================"
print "DRY-RUN SUMMARY${PASS_TAG}: warnings=$WARN_COUNT, failures=$FAIL_COUNT, sandbox_changes=$(( CREATED + UPDATED )) (created=$CREATED, updated=$UPDATED, unchanged=$UNCHANGED)"
print "========================================================================"
exit 0

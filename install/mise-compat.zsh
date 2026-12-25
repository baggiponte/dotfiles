# install/mise-compat.zsh — Shared helpers to detect whether the installed
# `mise` binary supports the bootstrap subcommands/flags required by this repo
# (`bootstrap --only` and `bootstrap plan --unprivileged`), and to safely
# upgrade an incompatible installation via its owning package manager.

mise_resolve_bin() {
	if [[ -n "${MISE_BIN:-}" && -x "$MISE_BIN" ]]; then
		print -r -- "$MISE_BIN"
		return 0
	fi

	local resolved=""
	resolved="$(whence -p mise 2>/dev/null || true)"
	if [[ -n "$resolved" && -x "$resolved" ]]; then
		print -r -- "$resolved"
		return 0
	fi

	if [[ -x "$HOME/.local/bin/mise" ]]; then
		print -r -- "$HOME/.local/bin/mise"
		return 0
	fi

	return 1
}

mise_install_method() {
	local bin="$1"
	local resolved="${bin:A}"
	local brew_prefix=""
	local brew_prefix_real=""

	if command -v brew &>/dev/null; then
		brew_prefix="$(brew --prefix 2>/dev/null || true)"
		[[ -n "$brew_prefix" ]] && brew_prefix_real="${brew_prefix:A}"
	fi

	if [[ -n "$brew_prefix" && ( "$bin" == "${brew_prefix}/"* || "$resolved" == "${brew_prefix}/"* || "$resolved" == "${brew_prefix_real}/"* ) ]]; then
		print -r -- "homebrew"
		return 0
	fi

	if [[ "$bin" == /opt/homebrew/* || "$resolved" == /opt/homebrew/* || "$bin" == /usr/local/Cellar/* || "$resolved" == /usr/local/Cellar/* ]]; then
		print -r -- "homebrew"
		return 0
	fi

	print -r -- "standalone"
}

mise_upgrade_hint() {
	local bin="$1"
	local method
	method="$(mise_install_method "$bin")"
	if [[ "$method" == "homebrew" ]]; then
		print -r -- "brew upgrade mise"
	else
		print -r -- "mise self-update -y"
	fi
}

mise_version_string() {
	local bin="$1"
	local ver=""
	ver="$(MISE_SELF_UPDATE_AUTO=0 MISE_TOOL_UPDATE_GLOBAL_AUTO=0 MISE_YES=0 "$bin" --version 2>/dev/null | tail -n1 || true)"
	print -r -- "${ver:-unknown}"
}

mise_bootstrap_missing_caps() {
	local bin="$1"
	local -a missing=()
	local bootstrap_help=""
	local plan_help=""

	if ! bootstrap_help="$(MISE_SELF_UPDATE_AUTO=0 MISE_TOOL_UPDATE_GLOBAL_AUTO=0 MISE_YES=0 "$bin" bootstrap --help 2>/dev/null)" \
		|| [[ "$bootstrap_help" != *"--only"* ]]; then
		missing+=("bootstrap --only")
	fi

	if ! plan_help="$(MISE_SELF_UPDATE_AUTO=0 MISE_TOOL_UPDATE_GLOBAL_AUTO=0 MISE_YES=0 "$bin" bootstrap plan --help 2>/dev/null)" \
		|| [[ "$plan_help" != *"--unprivileged"* ]]; then
		missing+=("bootstrap plan --unprivileged")
	fi

	if (( ${#missing[@]} > 0 )); then
		print -r -- "${(j:, :)missing}"
		return 1
	fi

	return 0
}

mise_ensure_bootstrap_compat() {
	local dry_run=false
	if [[ "${1:-}" == "--dry-run" ]]; then
		dry_run=true
	fi

	local mise_bin=""
	if ! mise_bin="$(mise_resolve_bin)"; then
		if [[ "$dry_run" == true ]]; then
			print -u2 "🚨 mise is not installed; cannot verify bootstrap compatibility."
			return 1
		fi
		print "ℹ️ mise is not yet installed; install/mise.zsh will install it."
		return 0
	fi

	local ver missing=""
	ver="$(mise_version_string "$mise_bin")"
	if missing="$(mise_bootstrap_missing_caps "$mise_bin")"; then
		print "✔︎ mise bootstrap capabilities verified ($ver, $mise_bin)"
		return 0
	fi

	local method upgrade_cmd
	method="$(mise_install_method "$mise_bin")"
	upgrade_cmd="$(mise_upgrade_hint "$mise_bin")"

	if [[ "$dry_run" == true ]]; then
		print -u2 "🚨 mise $ver ($mise_bin, $method) lacks required bootstrap capabilities: $missing"
		print -u2 "   Upgrade with: $upgrade_cmd"
		return 1
	fi

	print "⚠️ mise $ver ($mise_bin, $method) lacks required bootstrap capabilities: $missing"
	print "🏗️ upgrading mise via: $upgrade_cmd"

	if [[ "$method" == "homebrew" ]]; then
		if ! command -v brew &>/dev/null; then
			print -u2 "🚨 mise is installed under Homebrew ($mise_bin), but brew is not on PATH."
			print -u2 "   Ensure Homebrew is available and run: brew upgrade mise"
			return 1
		fi
		if ! brew upgrade mise; then
			print -u2 "🚨 failed to upgrade mise via Homebrew (\`brew upgrade mise\`)."
			return 1
		fi
	else
		# Respect minimum_release_age: never pass -f/--force, a pinned version, or env overrides.
		if ! "$mise_bin" self-update -y; then
			print -u2 "🚨 failed to upgrade mise via \`$mise_bin self-update -y\`."
			return 1
		fi
	fi

	rehash 2>/dev/null || true
	if ! mise_bin="$(mise_resolve_bin)"; then
		print -u2 "🚨 mise is no longer found after upgrade."
		return 1
	fi

	ver="$(mise_version_string "$mise_bin")"
	if ! missing="$(mise_bootstrap_missing_caps "$mise_bin")"; then
		print -u2 "🚨 mise is STILL incompatible after upgrade ($ver, $mise_bin, $method)."
		print -u2 "   Still missing: $missing"
		print -u2 "   This can happen if a newer release is held back by minimum_release_age, Homebrew is out of date, or another mise binary shadows PATH."
		return 1
	fi

	print "✔︎ mise upgraded and verified: $ver ($mise_bin)"
	return 0
}

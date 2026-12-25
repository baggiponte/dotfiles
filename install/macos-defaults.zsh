print "📍 applying macOS defaults..."

if ! typeset -f mise_bootstrap_missing_caps &>/dev/null; then
	source "${0:A:h}/mise-compat.zsh"
fi

if ! mise_bin="$(mise_resolve_bin)"; then
	print -u2 "🚨 mise not found; cannot apply macOS defaults."
	return 1 2>/dev/null || exit 1
fi

if ! mise_missing="$(mise_bootstrap_missing_caps "$mise_bin")"; then
	print -u2 "🚨 mise $(mise_version_string "$mise_bin") ($mise_bin) lacks required bootstrap capabilities: $mise_missing"
	print -u2 "   Upgrade with: $(mise_upgrade_hint "$mise_bin")"
	return 1 2>/dev/null || exit 1
fi

# Declared in mise/conf.d/macos-defaults.toml. mise writes only the values that
# differ and restarts Dock, Finder, Stage Manager, and the menu bar via a hook.
# Preview with: mise bootstrap --only macos-defaults --dry-run
# Use the home directory so the caller's project config cannot affect bootstrap.
"$mise_bin" --cd "$HOME" bootstrap --only macos-defaults --yes

# Bat theme.
if command -v bat &> /dev/null; then
	bat cache --build
fi

print "✔︎ done. Some settings may require logging out and back in."

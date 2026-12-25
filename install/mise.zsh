print "📍 checking mise is installed..."

if ! typeset -f mise_ensure_bootstrap_compat &>/dev/null; then
	source "${0:A:h}/mise-compat.zsh"
fi

# Ensure ~/.local/bin is on PATH without shadowing an existing mise on PATH.
if [[ -d "$HOME/.local/bin" && ":${PATH}:" != *":$HOME/.local/bin:"* ]]; then
	if whence -p mise &>/dev/null; then
		export PATH="$PATH:$HOME/.local/bin"
	else
		export PATH="$HOME/.local/bin:$PATH"
	fi
fi

if ! mise_resolve_bin &>/dev/null; then
	print "🏗️ installing mise via the official installer..."
	curl --fail --silent --show-error --location https://mise.run | sh
	if [[ ":${PATH}:" != *":$HOME/.local/bin:"* ]]; then
		export PATH="$HOME/.local/bin:$PATH"
	fi
	rehash 2>/dev/null || true
fi

if ! mise_bin="$(mise_resolve_bin)"; then
	print "🚨 unable to install mise, script $0 abort!"
	exit 2
fi

mise_ensure_bootstrap_compat || exit 1
mise_bin="$(mise_resolve_bin)"
print "✔︎ mise installed: $(mise_version_string "$mise_bin")"

print "📍 configuring /etc/zshenv and login shell..."
# Declared in mise/conf.d/bootstrap.toml. Preview with:
#   mise --cd "$HOME" bootstrap --only files,user --dry-run
"$mise_bin" --cd "$HOME" bootstrap --only files,user --yes

print "📍 installing globally configured mise tools..."
# Use the home directory so the caller's project config cannot affect bootstrap.
# Pass MISE_GITHUB_TOKEN when available to avoid GitHub's 60 req/hr anonymous limit.
if [[ -z "${MISE_GITHUB_TOKEN:-}" ]]; then
	if command -v gh &>/dev/null && gh_token="$(gh auth token 2>/dev/null)" && [[ -n "$gh_token" ]]; then
		MISE_GITHUB_TOKEN="$gh_token" "$mise_bin" --cd "$HOME" install
		unset gh_token
	else
		print "⚠️ MISE_GITHUB_TOKEN is unset and gh is not authenticated (GitHub API limit: 60 req/hr)."
		print "   Export MISE_GITHUB_TOKEN before running install.sh if mise install hits rate limits."
		"$mise_bin" --cd "$HOME" install
	fi
else
	"$mise_bin" --cd "$HOME" install
fi

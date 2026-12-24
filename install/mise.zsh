print "📍 checking mise is installed..."

# the official installer drops the binary in ~/.local/bin
export PATH="$HOME/.local/bin:$PATH"

if ! command -v mise &>/dev/null; then
	print "🏗️ installing mise via the official installer..."
	curl --fail --silent --show-error --location https://mise.run | sh
fi

if ! command -v mise &>/dev/null; then
	print "🚨 unable to install mise, script $0 abort!"
	exit 2
fi

print "✔︎ mise installed: $(mise --version)"

print "📍 configuring /etc/zshenv and login shell..."
# Declared in mise/conf.d/bootstrap.toml. Preview with:
#   mise --cd "$HOME" bootstrap --only files,user --dry-run
mise --cd "$HOME" bootstrap --only files,user --yes

print "📍 installing globally configured mise tools..."
# Use the home directory so the caller's project config cannot affect bootstrap.
# Pass MISE_GITHUB_TOKEN when available to avoid GitHub's 60 req/hr anonymous limit.
if [[ -z "${MISE_GITHUB_TOKEN:-}" ]]; then
	if command -v gh &>/dev/null && gh_token="$(gh auth token 2>/dev/null)" && [[ -n "$gh_token" ]]; then
		MISE_GITHUB_TOKEN="$gh_token" mise --cd "$HOME" install
		unset gh_token
	else
		print "⚠️ MISE_GITHUB_TOKEN is unset and gh is not authenticated (GitHub API limit: 60 req/hr)."
		print "   Export MISE_GITHUB_TOKEN before running install.sh if mise install hits rate limits."
		mise --cd "$HOME" install
	fi
else
	mise --cd "$HOME" install
fi

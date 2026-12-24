print "📍 Checking homebrew is installed..."

if ! command -v brew &>/dev/null; then
	print "🏗️ installing homebrew..."
	/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

eval "$(/opt/homebrew/bin/brew shellenv)"

if ! command -v brew &>/dev/null; then
	print "🚨 unable to install homebrew, script $0 abort!"
	exit 2
fi

brew bundle --file="$HOME/.config/Brewfile" || print "⚠️ some brew packages failed"

# Homebrew installs docker-compose and docker-buildx under lib/docker/cli-plugins.
# Point Docker at that directory instead of maintaining per-plugin symlinks.
if [[ -d "$(brew --prefix)/lib/docker/cli-plugins" ]] && [[ ! -f "$HOME/.docker/config.json" ]]; then
	mkdir -p "$HOME/.docker"
	cat > "$HOME/.docker/config.json" <<EOF
{
  "cliPluginsExtraDirs": [
    "$(brew --prefix)/lib/docker/cli-plugins"
  ]
}
EOF
fi

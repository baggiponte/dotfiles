#!/usr/bin/env zsh

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"

dry_run=false
sandbox_dir=""

usage() {
	print "Usage: install.sh [--dry-run [--sandbox <dir>]] [-h|--help]"
	print ""
	print "Options:"
	print "  --dry-run          Run preflight checks and sandbox link simulation without"
	print "                     modifying live files, packages, or macOS settings."
	print "  --sandbox <dir>    Directory for --dry-run simulation (implies --dry-run)."
	print "                     Kept after exit so a second pass can verify idempotency."
	print "  -h, --help         Show this help message."
}

while (( $# > 0 )); do
	case "$1" in
		--dry-run)
			dry_run=true
			shift
			;;
		--sandbox)
			if (( $# < 2 )); then
				print -u2 "Error: --sandbox requires a directory argument."
				usage >&2
				exit 2
			fi
			dry_run=true
			sandbox_dir="$2"
			shift 2
			;;
		-h|--help)
			usage
			exit 0
			;;
		*)
			print -u2 "Unknown argument: $1"
			usage >&2
			exit 2
			;;
	esac
done

if [[ "$dry_run" == true ]]; then
	dry_run_args=(--repo "$script_dir")
	[[ -n "$sandbox_dir" ]] && dry_run_args+=(--sandbox "$sandbox_dir")
	exec zsh "$script_dir/install/dry-run.zsh" "${dry_run_args[@]}"
fi

source "$script_dir/install/mise-compat.zsh"
mise_ensure_bootstrap_compat || exit 1

print "📍 requesting admin privileges..."
sudo -v
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

# +----------------+
# | clone dotfiles |
# +----------------+
# This must run first so the install/ modules are available.

if ! [[ -d "$HOME/.config" ]]; then
	git clone "https://github.com/baggiponte/dotfiles" "$HOME/.config"
elif ! [[ -d "$HOME/.config/.git" ]]; then
	print "⚠️ '$HOME/.config' exists but is not a git repository."
	print "   Remove it manually and re-run."
	exit 1
elif [[ "$script_dir" != "$HOME/.config"* ]]; then
	print "📍 pulling latest dotfiles..."
	git -C "$HOME/.config" pull --ff-only
fi

# +------------------+
# | source install/  |
# +------------------+

install_dir="$HOME/.config/install"

steps=(
	prerequisites
	mise
	packages
	config
	python
	macos-defaults
)

for step in "${steps[@]}"; do
	source "$install_dir/${step}.zsh"
done

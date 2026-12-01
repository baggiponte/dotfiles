# https://wiki.archlinux.org/title/XDG_Base_Directory
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="$HOME/.cache"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_STATE_HOME="$HOME/.local/state"

ln -sf "$HOME/.config/.gitconfig" "$HOME/.gitconfig"
ln -sf "$HOME/Library/Mobile Documents/com~apple~CloudDocs/" "$HOME/icloud"

mkdir -p "$HOME/.local/bin"
for script in "$HOME/.config/scripts"/*(N); do
    name="${script:t}"
    [[ "$name" == *.md ]] && continue
    [[ -d "$script" ]] && continue
    ln -sf "$script" "$HOME/.local/bin/$name"
done

# +--------------------+
# | Agent instructions |
# +--------------------+
# Include coordinator-instructions.md across harnesses without locking each
# harness's main instructions file (Pi loads it via pi/agent/APPEND_SYSTEM.md).

coordinator_instructions="$HOME/.config/coordinator-instructions.md"

# Claude Code: native @-include inside ~/.claude/CLAUDE.md
mkdir -p "$HOME/.claude"
claude_md="$HOME/.claude/CLAUDE.md"
if [[ ! -f "$claude_md" ]]; then
    print -r -- "@~/.config/coordinator-instructions.md" > "$claude_md"
elif ! grep -Fqx "@~/.config/coordinator-instructions.md" "$claude_md"; then
    tmp="$(mktemp)"
    {
        print -r -- "@~/.config/coordinator-instructions.md"
        grep -Fvx "@~/.config/t3-code-instructions.md" "$claude_md" || true
    } > "$tmp"
    mv "$tmp" "$claude_md"
fi

# GitHub Copilot CLI: drop-in under ~/.copilot/instructions/ (keeps copilot-instructions.md free)
mkdir -p "$HOME/.copilot/instructions"
ln -sfn "$coordinator_instructions" "$HOME/.copilot/instructions/coordinator.instructions.md"
copilot_md="$HOME/.copilot/copilot-instructions.md"
if [[ -f "$copilot_md" ]] && grep -Fqx "@~/.config/t3-code-instructions.md" "$copilot_md"; then
    tmp="$(mktemp)"
    grep -Fvx "@~/.config/t3-code-instructions.md" "$copilot_md" > "$tmp" || true
    mv "$tmp" "$copilot_md"
fi

# Antigravity (standalone + T3 Code isolated config): drop-in plugin (keeps AGENTS.md free)
agy_plugin="$HOME/.gemini/config/plugins/coordinator"
mkdir -p "$agy_plugin/rules"
print -r -- '{"name": "coordinator"}' > "$agy_plugin/plugin.json"
ln -sfn "$coordinator_instructions" "$agy_plugin/rules/AGENTS.md"

for t3_agy_config in "$HOME/.t3/userdata/providers/antigravity"/*/config(N); do
    if [[ -L "$t3_agy_config/plugins" || ! -e "$t3_agy_config/plugins" ]]; then
        ln -sfn "$HOME/.gemini/config/plugins" "$t3_agy_config/plugins"
    elif [[ -d "$t3_agy_config/plugins" ]]; then
        ln -sfn "$agy_plugin" "$t3_agy_config/plugins/coordinator"
    fi
done

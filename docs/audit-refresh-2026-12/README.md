# Dotfiles: Audit Refresh & `mise bootstrap` Reassessment (Dicembre 2026)

- **Repository:** `/Users/baggiponte/.config` (`baggiponte/dotfiles`)
- **Data audit:** 2026-12-23
- **Ambiente osservato:** `macOS 26.3.2` (`arm64`), Homebrew `7.0.22`, `mise 2026.12.15`, `uv 0.14.0`
- **Modalità:** Strettamente non distruttiva (solo Gemini Neon / Antigravity). Nessuna modifica a `~/.config`, `~/`, app, dati o git live; nessun merge; nessun file di segreti/credenziali letto o riportato.

> [!NOTE]
> **Trasparenza operativa sui probe iniziali:**
> 1. La prima esecuzione esplorativa di `mise --cd "$HOME" bootstrap --only macos-defaults --dry-run` ha attivato il setting pre-esistente `settings.self_update.auto = true` in `mise/config.toml`, aggiornando il binario `~/.local/bin/mise` da `2026.12.7` a `2026.12.15` (nessun default macOS è stato scritto).
> 2. Una probe esplorativa iniziale di `brew bundle check` (prima della creazione dello script isolato) ha eseguito il refresh predefinito dei metadati tap Homebrew (`35cfee0df9` → `445fba243a`; nessun pacchetto installato o aggiornato).
> 3. L'entrypoint dry-run isolato (`bootstrap-dry-run.zsh`) forza esplicitamente `MISE_SELF_UPDATE_AUTO=0`, `MISE_TOOL_UPDATE_GLOBAL_AUTO=0`, `MISE_YES=0`, `HOMEBREW_NO_AUTO_UPDATE=1` e `HOMEBREW_NO_ENV_HINTS=1`. Il confronto `git status --porcelain=v1` prima e dopo l'intero audit è **bit-for-bit identico**.

---

## 1. Sintesi Esecutiva

1. **Storia recuperata (`origin/feat/mise-bootstrap-audit`):** la precedente esplorazione del **2026-08-20** (su `mise 2026.8.9`, commit `5594443`, oggi **194 commit dietro `origin/main`**) aveva lasciato un checkpoint a 2 mesi (`2026-10-20`) su `brew-cask:` e `jdx/mise` PR #11910. Nel frattempo su `main` sono già approdati `install/mise.zsh`, la **Fase 2 `macos-defaults` via `mise bootstrap`** (PR #13), il fix Docker buildx (PR #12), `mise activate` live (PR #14) e il wiring multi-harness di `coordinator-instructions.md` (PR #50).
2. **Esito del checkpoint su `mise 2026.12.15`:** `jdx/mise` PR #11910 è stata chiusa senza merge, ma il rifiuto su `brew-cask:` in `apply`/`plan` e i font core sono stati risolti. **Restano però due blocchi concreti** per migrare casks e tap di terze parti fuori da Homebrew: (a) `mise bootstrap packages upgrade` salta i cask posseduti da Homebrew (`leaving unchanged`); (b) le formule da tap di terze parti reali del tuo `Brewfile` come `databricks/tap/databricks` vanno ancora in **crash** nel sandbox Ruby di mise (`LoadError: cannot load such file -- utils/github/api`).
3. **Verdetto architetturale (Nix-like vs `mise` vs Homebrew):** l'approccio ottimale su macOS rimane un **ibrido pragmatico a 4 layer**: **Homebrew (`Brewfile` curato)** per casks GUI, font, tap di terze parti, librerie C dinamiche e servizi Homebrew; **`mise`** per runtime/CLI dev (mai Python), policy `agy`, `macos-defaults` e task/preflight; **`uv`** proprietario esclusivo di Python; **`install/` + migrazione selettiva `[bootstrap.files]`/`[bootstrap.user]`/`[dotfiles]` (con `exclude` esplicito)**.
4. **Policy `agy` via `mise` e `.zlogin` shim:** verificata e intatta. Test empirico su **`jdx/mise` #8188 superato** su `mise 2026.12.15`: `~/.local/share/mise/agy-shim` sopravvive in testa a `$PATH` anche dopo `_mise_hook`, `_mise_hook_precmd` e `mise hook-env` su `chpwd`. Rimangono da chiudere (dopo review) tre dettagli: tracciare `zsh/.zlogin` in git, ricreare `agy-shim/agy` nel bootstrap e decidere la rimozione del duplicato `cask "antigravity-cli"` (313,7 MB, oggi completamente oscurato).
5. **Audit configurazione attiva (20 finding con evidenze concrete):** emersi **2 rischi urgenti di igiene git/segreti** (`main` divergente `[ahead 2, behind 2]`, `.npmrc` `0600` e `gcloud/` untracked — con `gcloud/` non ignorato nemmeno su `origin/main`), **6 artefatti runtime rotti** (tra cui `LaunchAgent` `com.user.mise-upgrade-cf.plist` in exit `78`, 4 symlink rotti in `~/.local/bin`, 31/31 symlink rotti in `pi/agent/skills/`, `claude-code` `missing` in `mise`), **7 duplicazioni/shadowing** (tra cui `~/.config/git/ignore` completamente inattivo e 15 dipendenze non-leaf nel `Brewfile`) e **5 residui/drift** di app disinstallate o script non linkati.

---

## 2. Recupero History, Precedente Esplorazione `mise bootstrap` & WIP Attuale

### 2.1 Stato Git Attuale di `/Users/baggiponte/.config`

- **Branch locale:** `main` su `a437667` (`[ahead 2, behind 2]` rispetto a `origin/main` `119ab0e`).
- **Commit solo locali (da preservare):**
  - `aba9c56` (`nvim: use ty`) — `nvim/lua/baggiponte/lsp.lua`
  - `a437667` (`agents: add something they should never do`) — `coordinator-instructions.md`
- **Commit solo su `origin/main` (non ancora integrati localmente):**
  - `6a1c842` (`zsh: disable mlflow telemetry; git: ignore mlflow, npmrc, glab state (#51)`) — aggiunge `MLFLOW_DISABLE_TELEMETRY=true` e ignora `/.npmrc`, `glab-cli/minder-prompt.json`, `/mlflow/`.
  - `119ab0e` (`zsh: fix cache races on restored Rex sessions; bump rex-navigator (#53)`) — tocca `zsh/include/{cache,completion}.zsh` e `nvim/nvim-pack-lock.json` (**conflitto potenziale con il WIP locale su `nvim/nvim-pack-lock.json`**).
- **Branch remoti rilevanti:**
  - `origin/feat/mise-bootstrap-audit` (`5594443`, merge-base `780bd91`, 194 commit dietro `origin/main`) — vecchia esplorazione `mise bootstrap`.
  - `origin/claude/project-thread-d3sood` — PR aperta #52 (`nvim: update the config for Neovim 0.13`).
- **Stash / tag / worktree aggiuntivi:** nessuno (nessun altro branch `mise bootstrap` perso nel reflog o negli oggetti dangling).

### 2.2 Inventario WIP Locale (Intoccato e da Preservare)

- **File tracciati modificati (unstaged):**
  - `Brewfile` (`+48/-7`, generato da `brew-cleanup`: rimuove `ampcode/tap`, `claude`, `microsoft-powerpoint`; aggiunge `openclaw/tap`, 9 formule, 15 cask; mantiene `cask "antigravity-cli"` a riga 186).
  - `mise/conf.d/macos-defaults.toml` (`+15`: `NSUserKeyEquivalents` per profili e tab di Google Chrome).
  - `mise/config.toml` (`+2`: `hunk = "latest"` e `antigravity-cli = { version = "latest", minimum_release_age = "1d", auto_update = true }`).
  - `nvim/nvim-pack-lock.json` (`+20/-20`).
- **File/directory untracked:**
  - `zsh/.zlogin` (non segreto: shim esclusivo `agy`).
  - `hunk/` (`config.toml`, 183 byte).
  - **Attenzione segreti/stato (NON letti):** `.npmrc` (mode `0600`, già ignorato in `origin/main` #51 ma non sul `HEAD` locale), `gcloud/` (**NON ignorato né su `HEAD` locale né su `origin/main`**), `glab-cli/minder-prompt.json` e `mlflow/` (già ignorati su `origin/main` #51).

### 2.3 Cosa Era Emerso ad Agosto 2026 (`mise 2026.8.9`) vs Verifica Oggi (`mise 2026.12.15`)

| Area / Blocco (Agosto 2026, `mise 2026.8.9`) | Stato su `main` oggi | Verifica empirica su `mise 2026.12.15` (dry-run isolato) | Verdetto |
| --- | --- | --- | --- |
| `macos-defaults` (solo scalari; array non supportati) | **Già migrato** in PR #13 (`mise/conf.d/macos-defaults.toml` + `install/macos-defaults.zsh`) | **Funziona anche con array e dict** (`NSUserDictionaryReplacementItems` + Chrome `NSUserKeyEquivalents`): `80/81` già allineati, 1 diff (`screencapture target`) | **Confermato in `mise`** |
| `brew:` core formulae | Ancora in `Brewfile` | `status`/`plan`/`apply --dry-run`/`upgrade --dry-run` OK su `ripgrep`, `jq`, `hello` | **Maturo**, ma opzionale (vedi §6) |
| `brew-cask:` su cask gestiti da Homebrew (`adopt = true`, watch PR #11910) | Ancora in `Brewfile` | PR #11910 chiusa senza merge; `apply`/`plan`/`status` **non rifiutano più** (`alt-tab`), **MA `upgrade --dry-run` salta** (`installed and managed by Homebrew; leaving unchanged`) | **Tenere in `brew bundle`** |
| Font casks (`homebrew/cask-fonts` falliva JSON API) | Ancora in `Brewfile` | **Risolto** (`font-hack-nerd-font`, `font-fira-code-nerd-font` funzionano via core cask API) | Funziona, ma coerente tenerli con gli altri cask in `Brewfile` |
| Tap di terze parti (`databricks/tap`, `anomalyco/tap`, `openclaw/tap`, ecc.) | In `Brewfile` con `trusted: true` | Cask semplici OK (`entire`, `aerospace`), **MA `brew:databricks/tap/databricks` va in crash (exit 1)** nel sandbox Ruby (`LoadError: cannot load such file -- utils/github/api`) | **Blocco aperto → restano in `brew bundle`** |
| `[dotfiles]` `symlink-each` su `scripts/` | Ancora in `install/config.zsh` | **Footgun verificato:** senza `exclude`, `symlink-each` linka anche `*.md` e file in sottocartelle! Con `exclude = ["*.md", "subdir/**"]` si comporta correttamente | Usabile **solo con `exclude` esplicito**; wiring T3/Claude resta in script |
| `[bootstrap.files."/etc/zshenv"]` + `[bootstrap.user]` | Ancora in `install/prerequisites.zsh` | `plan --unprivileged` e `--only files,user --dry-run` convergono puliti | **Candidato solido per Fase 4** |
| Xcode CLT (prima solo GUI `xcode-select --install`) | `install/prerequisites.zsh` | Nuovo `mise bootstrap macos command-line-tools` (headless via `softwareupdate`); `status` OK | Utile su clean install; resta `xcodebuild -license accept` |
| Python 100% `uv`-owned | `install/python.zsh` + `uv/uv.toml` | Confermato: zero `python` in `mise/config.toml` | **Vincolo hard invariato** |

---

## 3. Audit Configurazione Attiva e Repository `~/.config`

> [!IMPORTANT]
> Ogni finding sotto è basato **esclusivamente su evidenze strutturali o runtime verificabili** (symlink rotti, exit code `launchctl`, assenza binari/app in `PATH`/`/Applications`/`brew`/`mise`, shadowing confermato con `which -a` o `git check-ignore`), **mai** sulla data di modifica o assenza di uso recente.

### 3.1 Mappa Sintetica dello Stato Attuale
- **Linking `~` → `~/.config`:** `/etc/zshenv` (`ZDOTDIR="$HOME/.config/zsh"`), XDG in `zsh/.zshenv`, symlink diretti (`~/.gitconfig`, `~/icloud`, `~/OneDrive - Agile Lab`, `~/.pi/agent`, 11/12 script in `~/.local/bin`), wiring `coordinator-instructions.md` su Claude, Copilot, Antigravity e T3 Code. Nessun dotfile manager esterno (`stow`/`chezmoi`/`nix`).
- **Package manager:** Homebrew (`8` tap, `71` leaves, `180` formule totali installate, `36` casks, `1` servizio `colima` fermo); `mise` (`9` tool globali dichiarati, `7` orfani/di progetto con shim globali, `5` versioni in coda prune); `uv` (`4` tool, Python `3.11`–`3.15`); `rustup`/`cargo` base; binari standalone in `~/.local/bin` (`mise`, `plannotator`, `gwscli`, `herdr-core`, `amp`, `t3`, `anarlog`, `flywheel`, `llama`, `yab`).

### 3.2 Finding Concreti — A. Artefatti Runtime Rotti / Fallenti

| # | Percorso / Risorsa | Categoria | Evidenza concreta | Rischio / Azione proposta |
| --- | --- | --- | --- | --- |
| 1 | `~/Library/LaunchAgents/com.user.mise-upgrade-cf.plist` | LaunchAgent rotto + ridondante | Invoca `/opt/homebrew/bin/mise up cf` (inesistente: `mise` è in `~/.local/bin/mise`). `launchctl list` riporta exit `78` (`EX_CONFIG`). Ridondante con `tool_update.global_auto = true` in `mise/config.toml`. | **Basso** — `launchctl bootout` + rimozione plist (Fase 1). |
| 2 | `~/.local/bin/{but,buzz,herdr-app,paseo}` | 4 symlink rotti | Puntano ad app non installate (`GitButler.app`, `Buzz.app`, `Herdr.app`, `Paseo.app` assenti in `/Applications`, `~/Applications`, Spotlight). | **Molto basso** — rimuovere i 4 symlink; preservare `~/.paseo`/`herdr-core` salvo conferma (Fase 1). |
| 3 | `~/.local/bin/hermes` | Wrapper morto | Esegue `exec "$HOME/.hermes/hermes-agent/venv/bin/hermes"`, ma `~/.hermes` non esiste. | **Molto basso** — rimuovere script (Fase 1). |
| 4 | `~/.config/pi/agent/skills/*` | 31/31 symlink rotti (gitignored) | Puntano a `../../../.agents/skills/<name>` → risolve in `~/.config/.agents/skills/` (inesistente; residuo dello spostamento del 5 ott da `~/.pi/agent` a `~/.config/pi/agent`). La directory reale è `~/.agents/skills/` (12 skill). | **Basso** — ripulire e rigenerare con `skills` CLI (Fase 1). |
| 5 | `~/.config/raycast/` | Config orfana + symlink rotto (gitignored) | `Raycast.app` non installata (sostituita da `Tinycast.app`). `raycast/extensions/node_modules` è un symlink rotto verso `/Applications/Raycast.app/...`. | **Basso** — rimuovere directory locale (e valutare pulizia `.gitignore`, Fase 1). |
| 6 | `mise/config.toml` → `claude-code = "latest"` | Tool `mise` rotto / `missing` | `mise ls` e `mise doctor` riportano `aqua:anthropics/claude-code@2.1.356 (missing)`; `which -a claude` vuoto, nonostante `~/.claude/CLAUDE.md` e alias attivi. | **Non rimuovere** — segnalare per reinstallazione (`mise install claude-code`) o decisione esplicita. |

### 3.3 Finding Concreti — B. Duplicazioni, Shadowing e Conflitti

| # | Percorso / Risorsa | Categoria | Evidenza concreta | Rischio / Azione proposta |
| --- | --- | --- | --- | --- |
| 7 | `Brewfile:186` (`cask "antigravity-cli"`) vs `mise/config.toml` | Duplicato + binario oscurato | Cask Homebrew `1.6.3` (313,7 MB, `/opt/homebrew/bin/agy`) è completamente oscurato in tutte le shell (`zsh -c`, `-lc`, `-lic`) da `mise` `antigravity-cli` `1.6.2` + `agy-shim`. | **Medio (attenzione)** — preservare `mise` + `.zlogin`; rimuovere il solo cask Homebrew **dopo conferma** e fuori da una sessione `agy` dipendente da esso (Fase 2). |
| 8 | `~/.config/git/ignore` vs `~/.config/.gitignore.global` | File tracciato completamente inattivo | `.gitconfig` imposta `core.excludesFile = ~/.config/.gitignore.global`; Git ignora quindi `$XDG_CONFIG_HOME/git/ignore`. Verificato con `git check-ignore -v .claude/settings.local.json`: **nessun match**. | **Basso** — consolidare in un solo file (preferibilmente XDG `git/ignore` togliendo `core.excludesFile`, oppure fondere in `.gitignore.global`, Fase 1). |
| 9 | `~/.zprofile` e `~/.zshrc` (Flywheel) | Startup file irraggiungibili | `/etc/zshenv` imposta `ZDOTDIR="$HOME/.config/zsh"`: zsh non legge mai `~/.zprofile` o `~/.zshrc`. Contengono solo PATH `~/.local/bin` (già in `zsh/.zshenv`). | **Molto basso** — rimuovere (Fase 1). |
| 10 | `~/.config/zsh/include/tmux.zsh` | Branch runtime morto | Attiva auto-tmux solo se `TERM_PROGRAM == ghostty`. Ghostty non è installato (sostituito da `Rex.app`, che integra i keybinding tmux in `rex/tmux.lua`). | **Medio** — rimuovere o adattare solo dopo conferma (Fase 2). |
| 11 | `Brewfile` — 15 formule non-leaf (es. `node`, `python@3.14`) | Bloat da dump + overlap manager | `scripts/brew-cleanup` esegue `brew bundle dump --no-go`, scrivendo 15 dipendenze (`node` per `pi-coding-agent`/`todoist-cli`, `python@3.14` per `gcloud-cli`, `openssl@3`, `readline`, `sqlite`, `tree-sitter`, `ripgrep`, `gnupg`, ecc.). **Non disinstallare** da Homebrew (romperebbe i consumer), ma evitare di fissarle come top-level nel `Brewfile`. | **Basso/Medio** — passare a `Brewfile` curato/leaf-only (Fase 3). |
| 12 | `stylua/.stylua.toml` vs `nvim/.stylua.toml` | Config formatter duplicata/divergente | `stylua/.stylua.toml` imposta `column_width = 120`, `nvim/.stylua.toml` no. `.pre-commit-config.yaml` usa `--config-path nvim/.stylua.toml`; zero riferimenti a `stylua/.stylua.toml` nel repo. | **Basso** — unificare in una sola config (Fase 2). |
| 13 | `~/.config/opencode.json` vs `~/.config/opencode/opencode.jsonc` | Config split / posizione anomala | `opencode.json` alla root di `~/.config` dichiara solo MCP `logfire` (letto probabilmente solo con `cwd=~/.config`), mentre la config XDG attiva è `opencode/opencode.jsonc`. | **Medio** — confermare se integrare `logfire` in `opencode/opencode.jsonc` o rimuovere `opencode.json` (Fase 2). |
| 14 | `install/packages.zsh` (symlink `docker-buildx`) | Logica bootstrap rotta + ridondante | `command -v docker-buildx` fallisce (il binario è in `/opt/homebrew/lib/docker/cli-plugins`, non in `$PATH`), quindi `~/.docker/cli-plugins/docker-buildx` manca. Ma `~/.docker/config.json` imposta già `cliPluginsExtraDirs: ["/opt/homebrew/lib/docker/cli-plugins"]`. | **Basso** — rimuovere il loop symlink manuale in `install/packages.zsh` lasciando `cliPluginsExtraDirs` (Fase 3). |

### 3.4 Finding Concreti — C. Config di App Disinstallate, Drift & Residui

| # | Percorso / Risorsa | Categoria | Evidenza concreta | Rischio / Azione proposta |
| --- | --- | --- | --- | --- |
| 15 | `~/.config/ghostty/config` (tracciato) | Config di app disinstallata | `Ghostty.app` e binario `ghostty` assenti ovunque; sostituito da `Rex.app`. | **Basso** — archiviare/rimuovere previa conferma (Fase 2). |
| 16 | `~/.config/zed/` (tracciato + stato gitignored) | Config/stato di app disinstallata | `Zed.app` e binario `zed` assenti ovunque. | **Basso** — pulire backup locali; confermare prima di togliere `keymap.json`/`settings.json` (Fase 2). |
| 17 | `~/.config/pypoetry/` (untracked vuota) & `~/.config/zsh-refactor-review/` (excluded) | Residui orfani | `poetry` non installato (`uv` attivo). `zsh-refactor-review/` contiene un vecchio server review del 26 ott con `server.pid` `48370` non attivo. | **Molto basso** — eliminare entrambi + voce in `.git/info/exclude` (Fase 1). |
| 18 | File backup vari | Residui locali | `Brewfile.bak`, `karabiner/karabiner.json.bak-screenshot`, `karabiner/automatic_backups/karabiner_20260907.json`, `zed/settings_backup.json`, `~/.pi/agent.backup-20261005-222026`, `/Applications/Moka.app.bak-20261209`. | **Basso** — pulizia selettiva dopo conferma (Fase 1/2). |
| 19 | `scripts/tmux-halt` & `install/python.zsh` | Drift script di bootstrap | `scripts/tmux-halt` (tracciato dal 26 set) non è linkato in `~/.local/bin` (11/12 script linkati). `install/python.zsh` installa `3.10`–`3.13`, mentre il sistema usa `3.11`–`3.15` (senza `3.10`). | **Basso** — riallineare in Fase 3. |
| 20 | Tool `mise` non dichiarati in `config.toml` (7) | Drift stato locale `mise` | `tuicr`, `go`, `hugo-extended`, `lua-language-server`, `oxfmt`, `oxlint`, `stylua` (quest'ultimo dichiarato solo in `nvim/mise.toml`) hanno shim globali attivi. | **Informativo** — decidere se mantenerli project-scoped o promuoverne alcuni nel globale. |

### 3.5 Esplicitamente NON Classificati Come Inutilizzati (Da Preservare)
- **`~/.config/marimo/marimo.toml`:** `marimo` non è installato globalmente, ma è molto probabile l'invocazione via `uvx marimo` o venv di progetto (che leggono comunque `~/.config/marimo/marimo.toml`). **Non rimuovere senza conferma.**
- **`~/.config/{amp,mole,terminal-browser}/`:** directory XDG vuote appartenenti ad app **effettivamente installate**. Lasciare intatte.
- **Segreti e override host/lavoro:** tutti i file gitignored (`gh/hosts.yml`, `codex/`, `github-copilot/`, `glab-cli/config.yml`, `notion/`, `pi/agent/{auth,mcp-auth}.json`, `todoist-cli/config.json`, `~/work/.gitconfig`, `~/.ssh/`, `~/.gnupg/`, Keychain) e gli untracked `.npmrc` e `gcloud/` restano intoccati e mai ispezionati nel contenuto.

---

## 4. Verifica Policy `agy` via `mise`, `.zlogin` Shim & Test Empirico `jdx/mise` #8188

### 4.1 Stato Esatto Verificato (Preservato al 100%)
- **`mise/config.toml` (WIP locale, righe 10–11):**
  ```toml
  antigravity-cli = { version = "latest", minimum_release_age = "1d", auto_update = true }
  ```
- **`zsh/.zlogin` (WIP locale, attualmente UNTRACKED):**
  ```zsh
  # BEGIN agy-only mise shim (Plannotator login shell)
  if [[ -x "$HOME/.local/share/mise/agy-shim/agy" ]]; then
    path=("$HOME/.local/share/mise/agy-shim" $path)
    export PATH
  fi
  # END agy-only mise shim
  ```
- **Target shim:** `~/.local/share/mise/agy-shim/` contiene **esclusivamente** `agy -> ~/.local/share/mise/shims/agy` (risolve `1.6.2`).

### 4.2 Test Empirico `jdx/mise` #8188 su `mise 2026.12.15`
La ricerca su `jdx/mise` aveva segnalato l'issue **#8188** (`mise hook-env` che ripristina `PATH` da `__MISE_ORIG_PATH` scartando aggiunte fatte in `.zlogin`). Testato empiricamente in subshell `env -i` pulite con `MISE_SELF_UPDATE_AUTO=0`:
- `zsh -lc` (login non interattiva, come Plannotator): `PATH` inizia con `~/.local/share/mise/agy-shim`, `which agy` → `agy-shim/agy`.
- `zsh -lic` (login interattiva): prima e dopo `_mise_hook`, `_mise_hook_precmd` **e dopo `cd` in una directory con `mise.toml` che riscrive `_.path` via `mise hook-env --reason chpwd`**: `~/.local/share/mise/agy-shim` **rimane all'indice 0 di `$PATH`** e `which agy` rimane `agy-shim/agy`.
- **Esito:** su `mise 2026.12.15` **#8188 non rompe la tua policy `.zlogin`**.

### 4.3 Gap di Riproducibilità & Stato Altri AI Provider (Invariati)
- **Gap su clean install:** (1) `zsh/.zlogin` non è ancora tracciato in git; (2) nessuno script in `install/` ricrea `~/.local/share/mise/agy-shim/agy`.
- **Altri provider (zero modifiche pianificate o eseguite):**
  - `claude`: `mise` (`claude-code` attualmente `missing`, da verificare) · `~/.claude/`
  - `codex`: Homebrew cask `codex` · `~/.codex/`, `~/.config/codex/`
  - `opencode`: Homebrew `anomalyco/tap/opencode-v2` + cask `opencode-desktop` · `~/.config/opencode/`
  - `pi`: Homebrew `pi-coding-agent` · `~/.config/pi/agent`
  - `copilot`: Homebrew cask `copilot-cli` · `~/.copilot/`
  - `amp` / `t3` / `plannotator`: binari standalone in `~/.local/bin/` (+ casks `amp-app`/`t3-code`).

---

## 5. Studio Docs Ufficiali, Issue macOS & Confronto Nix-like vs `mise` vs Homebrew

### 5.1 Stato dell'Arte (Fine 2026)
- **`mise` (`jdx/mise`, `2026.12.x`)** — [mise.jdx.dev/bootstrap.html](https://mise.jdx.dev/bootstrap.html), [dev-tools/mise-lock.html](https://mise.jdx.dev/dev-tools/mise-lock.html), [environments/secrets/](https://mise.jdx.dev/environments/secrets/):
  - **Core molto maturo:** `[tools]` (`core`, `aqua`, `github`, `npm`, `pipx/uv`, `cargo`), `mise.lock`, `minimum_release_age`, `conf.d/`, `MISE_ENV`, `mise.local.toml`, `mise tasks`, companion **`fnox`** (`[secrets.fnox]` task-scoped per 1Password/Keychain/age/cloud).
  - **Edge case macOS documentati (e in parte verificati live):**
    - `mise bootstrap` `brew:`/`brew-cask:` ancora fragile su macOS: `databricks/tap/databricks` crasha sul sandbox Ruby (verificato oggi), #16123 (tap cask valutati prima di `[tools]` con Ruby 2.6 di sistema su Mac pulito), #13197/#13053 (sandbox Ruby `EPERM`), #12503 (dipendenze Linux su macOS), #14254 (`post_install_steps` saltati su OpenSSL), #14928 (conflitto ownership cask Homebrew).
    - #16647/#13654 (`macos-defaults` su container sandboxed senza Full Disk Access), #11187 (deadlock login shell sotto Rosetta x86_64 se `mise activate` è in `.zprofile`), #2910/#7218 (rate limit GitHub 60 req/h su clean install senza `MISE_GITHUB_TOKEN`), #4495 (librerie C dinamiche `openssl`/`libpq`/`pkg-config` non adatte a `mise`).
- **Homebrew (`4.5` → `7.0.22`)** — [docs.brew.sh/Brew-Bundle-and-Brewfile](https://docs.brew.sh/Brew-Bundle-and-Brewfile):
  - `brew bundle` e `brew services` integrati nel core; supporta `tap`, `brew`, `cask`, `mas`, `vscode`, `go`, `cargo`, `uv`, `npm` (`whalebrew` disabilitato); download paralleli di default, `brew version-install` (5.1), trust dei tap (`trusted: true` in 6.0), sandboxing migliorato (7.0).
  - Limiti strutturali: modello rolling-release senza lockfile né `minimum_release_age`, nessun rollback atomico di sistema/cask.
- **Nix-like (`nix-darwin` + Home Manager + `nix-homebrew` + Determinate Nix / Lix)** — [github.com/nix-darwin/nix-darwin](https://github.com/nix-darwin/nix-darwin), [github.com/zhaofengli/nix-homebrew](https://github.com/zhaofengli/nix-homebrew):
  - Su macOS 15+ (Sequoia) e 26 (Tahoe) resta un'astrazione che "perde": collisioni UID `_nixbld` (`301` vs `351`), Apple BTM che disabilita `org.nixos.nix-daemon`/`darwin-store` agli update OS, errori TCC `checkAppManagementPermission` in Home Manager (#8174, #8336), e necessità di delegare comunque le app GUI a Homebrew tramite `nix-homebrew`.
  - Inoltre `darwin-rebuild --rollback` **non è atomico su macOS**: ripristina `/run/current-system`, ma non annulla `system.defaults` omessi nella generazione precedente né fa rollback delle versioni dei cask Homebrew.

### 5.2 Matrice Comparativa sulle 9 Dimensioni

| Dimensione | Nix-like (`nix-darwin` + HM + `nix-homebrew`) | `mise`-centrico (`[tools]` + `mise bootstrap`) | Homebrew-centrico (`Brewfile` + `brew services`) | **Ibrido Raccomandato** (Homebrew + `mise` + `uv` + `install/`) |
| --- | --- | --- | --- | --- |
| **1. Tools / Packages / Casks** | Ottimo per CLI/lib pure Nixpkgs; **delega comunque GUI casks/MAS a Homebrew**. Attrito alto su tool nuovi/non pacchettizzati. | Best-in-class per runtime/CLI (`core`/`aqua`/`github`). `brew:`/`brew-cask:` bootstrap ancora fragile su tap reali (`databricks/tap` crash) e lib C (#4495). | Migliore copertura macOS su casks GUI, font, MAS, lib C (`openssl`, `libpq`), tap. Scarso su multi-versione per-progetto. | **Separazione netta:** Homebrew su casks/font/tap/lib C; `mise` su runtime e CLI dev; `uv` esclusivo su Python. |
| **2. Servizi (LaunchAgents / Daemons)** | Nativo e maturo (`launchd.user.agents` / `daemons` dichiarativi). | Nuovo `[bootstrap.services]` + `macos.launchd.*`, ancora giovane. | `brew services` integrato in `Brewfile` (`restart_service:`), limitato a formule Homebrew. | `brew services` per daemon Homebrew (`colima`, DB) + plist versionati solo se davvero necessari. |
| **3. Shell (`zsh`, `.zlogin`, shims vs activate)** | Dichiarativo (`programs.zsh`), ma rischio sovrascrittura `/etc/zshrc` agli upgrade macOS. | `mise activate zsh` in `.zshrc` + shims in `.zshenv`/`.zprofile`. Verificato: `agy-shim` in `.zlogin` sopravvive su `2026.12.15`. Attenzione a Rosetta (#11187). | Semplice (`brew shellenv`), nessun hook dinamico. | Mantenere catena attuale: `/etc/zshenv` → `.zshenv` → `.zprofile` → `.zshrc` (`mise activate` live) → `.zlogin` (`agy-shim` esclusivo). |
| **4. macOS Defaults & Symlink** | `system.defaults` + symlink read-only in `/nix/store` (serve rebuild per editare, salvo `mkOutOfStoreSymlink`). | `[bootstrap.macos.*]` già funzionante in produzione (PR #13, inclusi array/dict). `[dotfiles]` editabile, ma `symlink-each` richiede `exclude`. | Nessuno nativo (richiede script esterni o Stow/Chezmoi). | Dotfiles editabili live in `~/.config`, `macos-defaults` in `mise/conf.d/`, symlink base in `[dotfiles]` (con `exclude`) o `install/config.zsh`. |
| **5. Segreti & Host-Specific Config** | `sops-nix`/`agenix` + `darwinConfigurations.<host>` in `flake.nix`. Curva ripida. | `MISE_ENV`, `mise.local.toml`, `conf.d/`, SOPS + **`fnox`** (`[secrets.fnox]` task-scoped, 1Password/Keychain/age). | Solo `if` Ruby in `Brewfile` + `--no-secrets`. | `MISE_ENV` + `mise.local.toml` + `Brewfile.local` opzionale + `~/work/.gitconfig` + Keychain/`fnox`/`op` (zero segreti nel repo). |
| **6. Idempotenza** | Molto alta su Nix store; parziale su `system.defaults` e cask. | Alta (`mise install --locked`, `mise bootstrap plan`, `macos-defaults` convergente). | Alta per *presenza* (`brew bundle check`), bassa sulle versioni. | Alta: `brew bundle check`, `mise install`, `macos-defaults`, script link idempotenti verificati in doppia passata. |
| **7. Clean Install (Mac pulito)** | Attrito alto (CLT → Determinate/Nix → flake → TCC App Management #8174). | Molto rapido (`mise.run`), ma richiede `MISE_GITHUB_TOKEN` (rate limit 60/h) e cade su tap Ruby 2.6 (#16123). | Semplice e collaudato (CLT → Homebrew → `brew bundle`). | 3 step lineari: (1) CLT + `/etc/zshenv` → (2) Homebrew + `brew bundle` → (3) `mise` (+ `MISE_GITHUB_TOKEN`) + `uv` + `config.zsh` + `macos-defaults`. |
| **8. Upgrade & Supply-Chain** | `nix flake update` atomico su `flake.lock`; lag canale nixpkgs come buffer. | **Migliore ergonomia:** `minimum_release_age` (es. `1d` su `agy`), `mise.lock`, `mise upgrade --bump`, SLSA su `aqua`. | Rolling release immediato (`brew upgrade`), nessun cooldown o lockfile. | `mise` con `minimum_release_age` (+ `mise.lock` opzionale) per dev tool/CLI; Homebrew controllato on-demand (`brew outdated`). |
| **9. Rollback & Recovery** | Istantaneo su binari Nix (`darwin-rebuild --rollback`), **ma non atomico su defaults e cask**; rischio rottura `/nix` a major update macOS. | `git checkout` su `mise.toml`+`mise.lock` → `mise install --locked`; `mise dotfiles` ha undo locale. Nessun rollback su cask/defaults. | Più debole: solo `brew version-install`/`extract` manuale per singola formula; niente rollback cask. | Rollback via Git su dotfiles e `mise.lock`; approccio roll-forward consapevole su Homebrew casks + backup OS/Time Machine. |

---

## 6. Piano Incrementale Concreto (Post-Review Utente)

> [!WARNING]
> **Nessuno di questi step è stato eseguito.** Ogni fase è pensata come PR piccola, atomica e reversibile, da eseguire solo dopo tua approvazione.

### Fase 0 — Igiene Git & Blocco Rischio Segreti *(Prerequisito)*
1. Aggiungere `/gcloud/` a `.gitignore` (prima di qualsiasi `git add`).
2. Riallineare `main` con `origin/main` (rebase o merge dei 2 commit locali `aba9c56`, `a437667` su `119ab0e`, acquisendo da #51 gli ignore di `/.npmrc`, `glab-cli/minder-prompt.json`, `/mlflow/` e risolvendo il conflitto su `nvim/nvim-pack-lock.json`).
3. Separare il WIP corrente in commit puliti:
   - `mise` + `zsh/.zlogin` (confermando tracciamento della policy `agy` e `hunk`),
   - `mise/conf.d/macos-defaults.toml` (scorciatoie Chrome),
   - `Brewfile` aggiornato (o rimandato a Fase 3).

### Fase 1 — Bonifica Artefatti Rotti & Residui Sicuri *(Basso Rischio)*
1. Scaricare e rimuovere il LaunchAgent rotto `~/Library/LaunchAgents/com.user.mise-upgrade-cf.plist` (`launchctl bootout`).
2. Rimuovere i 4 symlink rotti (`but`, `buzz`, `herdr-app`, `paseo`) e `~/.local/bin/hermes`.
3. Ripulire i 31 symlink rotti in `~/.config/pi/agent/skills/` (e ri-linkare le skill desiderate via `skills` CLI).
4. Consolidare `~/.config/git/ignore` e `~/.config/.gitignore.global` in un solo file (consigliato: migrare tutto in `~/.config/git/ignore` e rimuovere `core.excludesFile` da `.gitconfig`).
5. Rimuovere `~/.zprofile` e `~/.zshrc` irraggiungibili, `~/.config/pypoetry/`, `~/.config/raycast/`, `~/.config/zsh-refactor-review/` (+ riga in `.git/info/exclude`).
6. Verificare `claude-code` (`missing` in `mise`): reinstallare (`mise install claude-code`) o aggiornare la policy se voluto.

### Fase 2 — Deduplicazione & Pulizia Config App Disinstallate *(Previa Conferma)*
1. Rimuovere il duplicato `cask "antigravity-cli"` (Homebrew) e relativa riga in `Brewfile:186`, preservando `mise` `antigravity-cli` e `.zlogin` shim (eseguire da terminale neutro, non dipendente da `/opt/homebrew/bin/agy`).
2. Rimuovere/archiviare (se confermato passaggio permanente a Rex / dismissione Zed): `ghostty/config`, `zsh/include/tmux.zsh`, `zed/`, backup locali (`Brewfile.bak`, `karabiner/*.bak*`, `~/.pi/agent.backup-*`, `/Applications/Moka.app.bak-20261209`).
3. Unificare `stylua/.stylua.toml` e `nvim/.stylua.toml`; integrare `logfire` MCP da `~/.config/opencode.json` in `opencode/opencode.jsonc` (oppure rimuoverlo).
4. Preservare `marimo/marimo.toml` (salvo conferma contraria).

### Fase 3 — Confini Puliti tra `Brewfile`, `mise`, `uv` & Fix Bootstrap Attuale
1. **Confini pacchetti:** mantenere **casks, font, tap di terze parti e `uv` in `Brewfile`**, passando a un `Brewfile` curato/leaf-only (rimuovendo le 15 dipendenze non-leaf come `node` e `python@3.14` dal dump, oppure introducendo uno script `brew-cleanup` che filtri le non-leaf).
2. **`install/config.zsh`:** aggiungere creazione idempotente di `~/.local/share/mise/agy-shim/agy -> ~/.local/share/mise/shims/agy` (così la policy `.zlogin` funziona anche su clean install) e rieseguire il linking così da includere `scripts/tmux-halt`.
3. **`install/packages.zsh`:** rimuovere il loop symlink manuale per `docker-buildx` (ridondante grazie a `cliPluginsExtraDirs` in `~/.docker/config.json`).
4. **`install/python.zsh`:** aggiornare la lista versioni Python (`3.11`–`3.15` invece di `3.10`–`3.13`).

### Fase 4 — Migrazione Selettiva `mise bootstrap` & Entrypoint `--dry-run`
1. Integrare l'entrypoint dry-run/preflight (`bootstrap-dry-run.zsh` o `install.sh --dry-run` + `mise run doctor`) nel repo per verificare drift, guardrail (`agy`, `uv`, segreti) e idempotenza prima di ogni bootstrap.
2. Migrare solo i componenti `mise bootstrap` pienamente maturi e già validati in dry-run:
   - `[bootstrap.files."/etc/zshenv"]` + `[bootstrap.user]` (`login_shell = "/bin/zsh"`),
   - opzionalmente `[dotfiles]` per `.gitconfig`, `~/icloud`, `scripts/` **solo con `exclude = ["*.md", ...]`** (lasciando in `install/config.zsh` il loop dinamico su `~/.t3/userdata/providers/antigravity/*` e `agy-shim`),
   - opzionalmente `mise.lock` globale + supporto `MISE_GITHUB_TOKEN` in `install/mise.zsh`.
3. Chiudere/archiviare il vecchio branch remoto `origin/feat/mise-bootstrap-audit` una volta recepito questo refresh.

### Fase 5 — Host-Specific & Segreti *(Opzionale / Incrementale)*
1. Formalizzare profili per host/lavoro tramite `MISE_ENV` + `mise.local.toml` (gitignored) + `Brewfile.local` opzionale, mantenendo `~/work/.gitconfig` via `includeIf`.
2. Valutare `fnox` (`[secrets.fnox]`) solo se servono segreti iniettati in `mise tasks` (altrimenti restano sufficienti Keychain + `pass` + `op`).

---

## 7. Prova Isolata / Dry-Run, Entrypoint Testato & Limiti di Verifica

### 7.1 Entrypoint Testato (`bootstrap-dry-run.zsh`)
Prototipo idempotente a 5 fasi (`zsh bootstrap-dry-run.zsh --repo /Users/baggiponte/.config --sandbox <dir>`):
1. **Preflight read-only:** versione macOS/arch, Xcode CLT, Homebrew, `mise`, `uv`, stato e divergenza git.
2. **Guardrail policy:** verifica `antigravity-cli` (`latest` / `1d` / `auto_update=true`), isolamento `uv` Python (zero `python` in `mise`), guardia esclusiva `agy-shim` in `zsh/.zlogin`, segnalazione (senza lettura) di percorsi untracked a rischio segreti (`.npmrc`, `gcloud/`).
3. **Simulazione symlink in `$SANDBOX_HOME`:** crea in sandbox `.gitconfig`, `icloud`, 12/12 script (`*.md` e sottocartelle esclusi), target `coordinator-instructions.md` e `agy-shim/agy`, confrontando anche il drift live (`tmux-halt` mancante in `~/.local/bin`).
4. **Drift pacchetti read-only:** `brew bundle check --no-upgrade`, delta `HEAD:Brewfile` vs working tree, conteggio non-leaf bloat (`15`), `mise ls` (`1` missing, `7` unconfigured, `5` prune-pending).
5. **Dry-run defaults:** `MISE_SELF_UPDATE_AUTO=0 MISE_TOOL_UPDATE_GLOBAL_AUTO=0 mise --cd "$HOME" bootstrap --only macos-defaults --dry-run` (`80` allineati, `1` diff `screencapture target`).

### 7.2 Esito Doppia Passata (Idempotenza)
- **Pass 1 (sandbox vuota):** `warnings=9, failures=0, sandbox_changes=19 (created=19, updated=0, unchanged=0)`
- **Pass 2 (stessa sandbox):** `warnings=9, failures=0, sandbox_changes=0 (created=0, updated=0, unchanged=19)` → **idempotenza confermata (`0` modifiche al secondo run)**.
- **Integrità repo live:** `diff -u git-status-before.txt git-status-after.txt` → exit `0` (nessuna modifica a `/Users/baggiponte/.config`).

### 7.3 Limiti Espliciti di Verifica
Questo dry-run isolato **NON può verificare** senza una VM macOS pulita o un'esecuzione live privilegiata:
1. **Cold start da Mac pulito:** installazione da zero di Xcode CLT (`xcode-select --install` GUI vs `mise bootstrap macos command-line-tools`), Homebrew in `/opt/homebrew` vuoto, `mise` e `uv`.
2. **Scritture privilegiate (`sudo`):** creazione/aggiornamento reale di `/etc/zshenv`, `sudo xcodebuild -license accept`, cambio shell con `chsh`.
3. **Installazione live di pacchetti/cask e side-effect:** download reali `brew bundle`, prompt Gatekeeper/TCC, script `postflight` dei cask, `mise install claude-code`, `uv python install`.
4. **Applicazione live dei `macos-defaults`:** scrittura sui plist reali, persistenza dopo `killall Dock/Finder/WindowManager/SystemUIServer` + logout/login e attivazione delle scorciatoie Chrome `NSUserKeyEquivalents`.
5. **Loop dinamico T3 Code:** `install/config.zsh` itera su `~/.t3/userdata/providers/antigravity/*/config` (la sandbox valida la struttura standalone `~/.gemini/config/plugins/coordinator`).
6. **Rate limit GitHub API su Mac pulito:** i download `aqua`/`github` di `mise` senza `MISE_GITHUB_TOKEN` possono comunque colpire il limite di 60 req/h in rete pubblica.

---

## 8. Rischi Espliciti & Decisioni da Confermare

### Rischi Principali
- **Rischio esposizione segreti su `git add` accidentale:** `gcloud/` non è in `.gitignore` né su `HEAD` locale né su `origin/main`, e `.npmrc` (`0600`) è ignorato solo su `origin/main` (#51). Va sistemato **prima** di qualsiasi commit (Fase 0).
- **Divergenza `main` + conflitto `nvim-pack-lock.json`:** `main` è `[ahead 2, behind 2]`; integrare `origin/main` richiede attenzione sul lockfile Neovim toccato da PR #53.
- **Rimozione `cask "antigravity-cli"`:** oggi è un duplicato oscurato da `mise`, ma va rimosso fuori da una sessione `agy` attiva e verificando subito `which -a agy` in login shell.
- **Footgun `mise` auto-update nei dry-run:** con `settings.self_update.auto = true` e `tool_update.global_auto = true`, un `mise bootstrap --dry-run` senza `MISE_SELF_UPDATE_AUTO=0 MISE_TOOL_UPDATE_GLOBAL_AUTO=0` può comunque auto-aggiornare `mise`/tool.
- **Footgun `[dotfiles]` `symlink-each`:** senza `exclude`, linka file Markdown e sottocartelle in `~/.local/bin`.

### Decisioni Confermate (Review Utente — 2026-12-24)
1. **Strategia pacchetti (`Brewfile` vs `mise`):** **Confermato `Brewfile` curato/leaf-only** per tutto Homebrew (casks, font, tap, formule core senza le 15 dipendenze non-leaf); `mise` resta su runtime/CLI dev e `macos-defaults`.
2. **Bonifica Fase 2 (confermata):**
   - **Da eseguire:** rimozione duplicato Homebrew `cask "antigravity-cli"`, rimozione `ghostty/config` + `zsh/include/tmux.zsh`, rimozione `zed/` (inclusi backup locali), unificazione `stylua/.stylua.toml` in `nvim/.stylua.toml` e consolidamento `opencode.json` (`logfire`) in `opencode/opencode.jsonc`, rimozione del **solo** backup `/Applications/Moka.app.bak-20261209`.
   - **Esplicitamente esclusi (non toccare):** nessuna reinstallazione di `claude-code` via `mise`; preservati `Brewfile.bak`, `karabiner/*.bak*`, `~/.pi/agent.backup-20261005-222026` e `marimo/marimo.toml`.
3. **Perimetro Fase 4 (`mise bootstrap`):** **Confermata migrazione selettiva** (`/etc/zshenv` + `[bootstrap.user]` + `install.sh --dry-run` + `mise.lock` globale; `install/config.zsh` resta per symlink + T3 Code + eventuale `agy-shim` se mantenuto; archiviazione vecchio branch `origin/feat/mise-bootstrap-audit`).
4. **Da confermare prima dell'esecuzione live:**
   - Chiarimento su `agy-shim` in `.zlogin` (se mantenerlo come difesa in profondità nel bootstrap oppure semplificarlo dopo la rimozione di `cask "antigravity-cli"` — fino a conferma resta preservato al 100%).
   - Via libera esplicito per avviare l'implementazione live fase per fase (Fase 0 → Fase 4).

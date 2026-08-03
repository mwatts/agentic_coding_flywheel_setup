# Plan: Using ACFS without oh-my-zsh / shell extensions

Status: planning notes only — no installer changes yet.

## Findings

ACFS targets a fresh **Ubuntu VPS** (not macOS). The installer is manifest-driven
(`acfs.manifest.yaml` → `scripts/generated/manifest_index.sh` → `install.sh`).

The shell-customization layer is isolated to two manifest modules:

- `shell.zsh` (`acfs.manifest.yaml:197`) — installs zsh, runs `chsh`
- `shell.omz` (`acfs.manifest.yaml:211`) — oh-my-zsh, powerlevel10k,
  zsh-autosuggestions, zsh-syntax-highlighting, `~/.acfs/zsh/acfs.zshrc`,
  `~/.p10k.zsh`, replaces `~/.zshrc` with a loader

Nothing in the agent stack depends on those modules:

- `agents.claude`, `agents.antigravity`, `agents.opencode` → depend on `base.system` only
- `agents.codex` → depends on `lang.bun`
- `stack.*` tools (ntm, mcp_agent_mail, ubs, beads, cass, dcg, ru, …) → `cli.modern` / `lang.bun`
- `acfs` CLI itself is plain Bash; PATH entries for `~/.local/bin`, `~/.cargo/bin`,
  `~/go/bin`, `~/.bun/bin` are mirrored into `~/.profile` and `~/.zprofile`
  (`install.sh:5242-5289`), so everything works from stock bash.

Interactive niceties (aliases, prompt, autosuggestions, zoxide/direnv/fzf/atuin
hooks) live entirely in `acfs/zsh/acfs.zshrc` and are lost when skipping — the
underlying binaries still install and work when invoked directly.

## How to install without oh-my-zsh (today, undocumented)

```bash
./install.sh --yes --skip shell.omz --skip shell.zsh
```

- Dependency resolver tolerates this: only `shell.omz` depends on `shell.zsh`;
  no other module depends on either.
- Caveat: both modules are `optional: false`, `tags: [critical]` — this path is
  technically possible but unsupported/untested upstream. `acfs doctor` may
  flag missing shell modules.
- Inspect first with `--print-plan` / `--list-modules`.

## Possible follow-up work (not started)

1. Add a documented `--no-shell-ux` alias (or `minimal` profile minus `shell.omz`)
   so the skip path is first-class.
2. Optional: ship a plain-bash rc snippet (aliases + tool hooks, no omz/p10k)
   users can source voluntarily.

## Full system-change inventory (default install, Ubuntu)

- Users/auth: creates `ubuntu` user, adds to `sudo` + `docker` groups;
  vibe mode writes `/etc/sudoers.d/90-ubuntu-acfs` (NOPASSWD:ALL)
- apt packages: base build tools, zsh, ripgrep/tmux/fzf/direnv/jq/gh/git-lfs,
  lsd/eza/bat/fd/btop/dust/neovim (best-effort), docker.io + compose plugin
- `/usr/local/bin`: `acfs`, `lazygit`, `lazydocker`, `flywheel-update-agents-md`
- `/etc`: GitHub CLI apt keyring + source list; sudoers drop-in (vibe mode)
- `$HOME`: `~/.acfs/` (state, logs, zshrc, docs), `~/.zshrc` replaced (old one
  backed up), `~/.p10k.zsh`, `~/.tmux.conf`, `~/.claude/`, `~/.bun`, `~/.cargo`,
  `~/go`, `~/.local/bin`; PATH export appended to `~/.profile`/`~/.zprofile`;
  bash→zsh handoff block appended to `~/.bashrc` for externally-managed users
- Default shell: `chsh -s zsh` (skipped by the plan above)
- Services: postgresql (system), agent-mail HTTP server on 127.0.0.1:8765
  (user unit), acfs-nightly-update timer (user unit), upgrade-resume unit;
  `loginctl enable-linger` enabled
- Language runtimes: bun, uv, rustup, go; Codex CLI + wrangler/vercel via
  `bun install -g`; Tailscale (best-effort)
- Skippable via flags: `--skip-postgres`, `--skip-vault`, `--skip-cloud`,
  `--skip <module>` (repeatable), `--only <module>`, `--print-plan`

## Dependency audit vs local macOS (2026-08-03)

ACFS dependency modules cross-checked against this Mac (`command -v`):

| Dependency (manifest module) | On this Mac? | Notes |
|---|---|---|
| curl, git, jq, gpg, unzip, tar, xz (`base.system`) | yes | system/homebrew |
| build toolchain (`build-essential` ≈ Xcode CLT) | yes | cc/make present |
| zsh (`shell.zsh`) | yes | /bin/zsh (macOS default) |
| oh-my-zsh + p10k (`shell.omz`) | no | intentionally absent |
| rg, tmux, fzf, direnv, gh, lsof, rsync, dig, nc (`cli.modern`) | yes | homebrew |
| eza, bat, fd (`cli.modern`, best-effort) | yes | |
| git-lfs (`cli.modern`) | no | |
| lsd (`cli.modern`) | no | eza covers same role |
| btop, dust, neovim (`cli.modern`, best-effort) | no | |
| strace (`cli.modern`) | n/a | Linux-only |
| docker (`cli.modern`) | yes | /usr/local/bin/docker |
| lazygit (`tools.lazygit`) | yes | |
| lazydocker (`tools.lazydocker`) | no | |
| tailscale (`network.tailscale`) | yes | |
| bun (`lang.bun`) | yes | already installed via brew |
| uv (`lang.uv`) | yes | |
| rustup/cargo (`lang.rust`) | yes | |
| go (`lang.go`) | yes | |
| node (`lang.nvm`) | yes (node) | nvm itself absent; node via brew |
| atuin (`tools.atuin`) | yes | |
| zoxide (`tools.zoxide`) | yes | |
| ast-grep (`tools.ast_grep`) | no | |
| claude (`agents.claude`) | yes | ~/.local/bin/claude |
| codex (`agents.codex`) | yes | brew — no bun needed locally |
| gemini (`agents.gemini`) | yes | |
| antigravity (`agents.antigravity`) | yes (`agy`) | ~/.local/bin/agy |
| opencode (`agents.opencode`) | yes | |
| vault (`tools.vault`) | no | `--skip-vault` exists |
| postgresql 18 (`db.postgres18`) | no | `--skip-postgres` exists |
| wrangler, supabase, vercel (`cloud.*`) | no | `--skip-cloud` exists |

Not checked here: the ~30 `stack.*`/`utils.*` Dicklesworthstone tools (ntm,
mcp_agent_mail, ubs, beads, cass, dcg, ru, …) — those are ACFS's payload, not
prerequisites; none present locally.

Takeaway: the heavyweight optional deps (postgres, vault, cloud CLIs) already
have skip flags; bun is only required by `agents.codex` in the manifest, and
codex is already installed via Homebrew on this machine.

## Minimal per-tool install list for macOS (no ACFS installer)

Every ACFS stack tool ships its own upstream `install.sh` (checksummed in
`checksums.yaml`); ACFS just orchestrates them. On macOS they can be run
directly, one per tool. Most are Rust or Go binaries installed to
`~/.local/bin`; `cargo install --git <repo>` is the fallback if an installer
turns out Linux-only. **Caveat: only tested by ACFS on Ubuntu — macOS support
per-tool is upstream's claim, not verified here.**

### Prerequisites still missing locally

```bash
brew install git-lfs ast-grep     # ast-grep needed by ubs
```

### Core agent-workflow tools

```bash
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/ntm/main/install.sh | bash                                 # ntm  — tmux agent cockpit
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/mcp_agent_mail_rust/refs/heads/main/install.sh | bash      # agent mail — MCP inter-agent messaging
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/destructive_command_guard/main/install.sh | bash           # dcg  — dangerous-command hook
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/ultimate_bug_scanner/main/install.sh | bash                # ubs  — bug scanner
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/beads_rust/main/install.sh | bash                          # br   — issue tracker
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/beads_viewer/main/install.sh | bash                        # bv   — beads TUI
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/coding_agent_session_search/main/install.sh | bash         # cass — session search
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/cass_memory_system/main/install.sh | bash                  # cm   — procedural memory
curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/coding_agent_account_manager/main/install.sh | bash        # caam — auth switching
```

### Optional (install on demand)

| Tool | Purpose | Install |
|---|---|---|
| ms | knowledge mgmt + semantic search | `curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/meta_skill/main/scripts/install.sh \| bash` |
| apr | automated plan reviser | `.../automated_plan_reviser_pro/main/install.sh` |
| jfp | curated prompt library | `curl -fsSL https://jeffreysprompts.com/install-cli.sh \| bash` |
| pt | stuck-process triage | `.../process_triage/main/install.sh` |
| ru | multi-repo updater | `.../repo_updater/main/install.sh` |
| slb | two-person rule for dangerous cmds | `.../simultaneous_launch_button/main/scripts/install.sh` |
| rch | remote compilation offload | `.../remote_compilation_helper/main/install.sh` |
| brenner_bot | research session manager | `.../brenner_bot/main/install.sh` |
| wa | WezTerm automation | no installer — `cargo install --git https://github.com/Dicklesworthstone/wezterm_automata` |
| fsfs | hybrid local search | `.../frankensearch/refs/heads/main/install.sh` |
| sbh | disk-pressure defense (cross-platform) | `.../storage_ballast_helper/main/scripts/install.sh` |
| casr | cross-agent session resumer | `.../cross_agent_session_resumer/main/install.sh` |
| asb | agent settings backup | `.../agent_settings_backup_script/main/install.sh` |
| dsr | self-releaser | `.../doodlestein_self_releaser/main/install.sh` |
| pcr | post-compact reminder hook | `.../post_compact_reminder/main/install-post-compact-reminder.sh` |
| srps | resource protection (ananicy-cpp) | **Linux-only — skip on macOS** |

(`...` = `https://raw.githubusercontent.com/Dicklesworthstone`)

### Small utils

giil, csctf, xf, tru (toon_rust), rano, mdwb, s2p — same pattern:
`curl -fsSL https://raw.githubusercontent.com/Dicklesworthstone/<repo>/main/install.sh | bash`.
rust_proxy, aadc, caut have no installer — `cargo install --git` from source.

### Script-free install of the 9 core tools (no `curl | bash`)

Verified 2026-08-03 via GitHub API: all core tools except ubs publish prebuilt
darwin-arm64 release binaries with sha256 files. Corrections to manifest
metadata: caam is Go (not TypeScript); cm ships a bun-*compiled* standalone
binary, so no bun runtime is needed to use it.

Option A — prebuilt binaries via `gh release download` (recommended):

```bash
mkdir -p ~/.local/bin && cd "$(mktemp -d)"
gh release download -R Dicklesworthstone/ntm                          -p 'ntm_darwin_arm64.tar.gz'
gh release download -R Dicklesworthstone/beads_viewer                 -p 'bv_darwin_arm64.tar.gz'
gh release download -R Dicklesworthstone/mcp_agent_mail_rust          -p 'mcp-agent-mail-aarch64-apple-darwin.tar.gz'
gh release download -R Dicklesworthstone/beads_rust                   -p '*darwin_arm64.tar.gz'
gh release download -R Dicklesworthstone/coding_agent_session_search  -p 'cass-darwin-arm64.tar.gz'
gh release download -R Dicklesworthstone/destructive_command_guard    -p 'dcg-aarch64-apple-darwin.tar.xz'
gh release download -R Dicklesworthstone/coding_agent_account_manager -p '*darwin_arm64.tar.gz'
gh release download -R Dicklesworthstone/cass_memory_system           -p 'cass-memory-macos-arm64'
for f in *.tar.gz *.tar.xz; do tar xf "$f"; done
chmod +x cass-memory-macos-arm64 && mv cass-memory-macos-arm64 ~/.local/bin/cass-memory
# move extracted binaries (ntm, bv, mcp-agent-mail, br, cass, dcg, caam) into ~/.local/bin
```

ubs (plain bash + modules/, uv-based):

```bash
git clone --depth 1 https://github.com/Dicklesworthstone/ultimate_bug_scanner ~/.local/share/ubs
ln -s ~/.local/share/ubs/ubs ~/.local/bin/ubs
```

Option B — build from source (Go/Rust toolchains already present):

```bash
go install github.com/Dicklesworthstone/ntm@latest
go install github.com/Dicklesworthstone/beads_viewer@latest          # binary lands as 'beads_viewer'; rename to bv
go install github.com/Dicklesworthstone/coding_agent_account_manager@latest
cargo install --git https://github.com/Dicklesworthstone/mcp_agent_mail_rust
cargo install --git https://github.com/Dicklesworthstone/beads_rust
cargo install --git https://github.com/Dicklesworthstone/coding_agent_session_search
cargo install --git https://github.com/Dicklesworthstone/destructive_command_guard
```

cm is TypeScript — building needs bun; use the release binary (Option A) or skip.
Note: installers also do post-install wiring the binary alone doesn't (dcg
registers a Claude Code hook in `~/.claude/settings.json`; mcp-agent-mail
needs MCP registration). That wiring must be done by hand — see each README.

### Recommended order for a Mac trial

1. `brew install git-lfs ast-grep`
2. Core block above (9 commands), verify each with `<tool> --help`
3. Add optionals only when a workflow needs them
4. Skip entirely: postgres, vault, wrangler/supabase/vercel, oh-my-zsh, srps

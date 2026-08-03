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

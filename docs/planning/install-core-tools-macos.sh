#!/usr/bin/env bash
# Install ACFS core stack tools on macOS (Apple Silicon) from prebuilt GitHub
# release binaries — no `curl | bash` of upstream install scripts.
# Companion to no-omz-usage-plan.md ("Option A").
#
# Requires: gh (authenticated), tar, shasum. Installs into ~/.local/bin.
# Usage: ./install-core-tools-macos.sh [--force]

set -euo pipefail

BIN_DIR="${HOME}/.local/bin"
UBS_DIR="${HOME}/.local/share/ubs"
FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

command -v gh >/dev/null || { echo "ERROR: gh CLI required (brew install gh)"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "ERROR: gh not authenticated (gh auth login)"; exit 1; }
[[ "$(uname -sm)" == "Darwin arm64" ]] || { echo "ERROR: script targets macOS arm64, got: $(uname -sm)"; exit 1; }

mkdir -p "$BIN_DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

installed=()
skipped=()
failed=()

# verify_sha <file> <sha256-file>  (sha file format: "<hash>  <name>")
verify_sha() {
  local file="$1" shafile="$2" expected actual
  expected="$(awk '{print $1; exit}' "$shafile")"
  actual="$(shasum -a 256 "$file" | awk '{print $1}')"
  [[ "$expected" == "$actual" ]]
}

# install_tool <repo> <asset-pattern> <bin-name>
install_tool() {
  local repo="$1" pattern="$2" bin="$3"
  local dir="$WORK/$bin" asset shafile found

  if [[ $FORCE -eq 0 ]] && command -v "$bin" >/dev/null; then
    echo "--- $bin: already installed ($(command -v "$bin")), skipping (use --force)"
    skipped+=("$bin")
    return 0
  fi

  echo "--- $bin: downloading from Dicklesworthstone/$repo"
  mkdir -p "$dir"
  if ! gh release download -R "Dicklesworthstone/$repo" -p "$pattern" -D "$dir"; then
    echo "    FAILED: download ($pattern)"
    failed+=("$bin")
    return 0
  fi
  # checksum asset is best-effort: not every repo publishes one
  gh release download -R "Dicklesworthstone/$repo" -p "${pattern}.sha256" -D "$dir" 2>/dev/null || true

  asset="$(find "$dir" -type f ! -name '*.sha256' | head -1)"
  shafile="$(find "$dir" -type f -name '*.sha256' | head -1)"

  if [[ -n "$shafile" ]]; then
    if verify_sha "$asset" "$shafile"; then
      echo "    sha256 OK"
    else
      echo "    FAILED: sha256 mismatch for $asset"
      failed+=("$bin")
      return 0
    fi
  else
    echo "    WARN: no sha256 asset published; skipping verification"
  fi

  case "$asset" in
    *.tar.gz|*.tar.xz) tar xf "$asset" -C "$dir" ;;
    *) ;; # raw binary
  esac

  # locate the executable: exact name first, else the single largest file
  found="$(find "$dir" -type f -name "$bin" ! -name '*.tar.*' | head -1)"
  if [[ -z "$found" ]]; then
    found="$(find "$dir" -type f ! -name '*.tar.*' ! -name '*.sha256' -exec du -k {} + | sort -rn | head -1 | cut -f2)"
  fi
  if [[ -z "$found" ]]; then
    echo "    FAILED: no binary found in archive"
    failed+=("$bin")
    return 0
  fi

  chmod +x "$found"
  mv -f "$found" "$BIN_DIR/$bin"
  echo "    installed -> $BIN_DIR/$bin"
  installed+=("$bin")
}

install_tool ntm                          'ntm_darwin_arm64.tar.gz'                     ntm
install_tool beads_viewer                 'bv_darwin_arm64.tar.gz'                      bv
install_tool mcp_agent_mail_rust          'mcp-agent-mail-aarch64-apple-darwin.tar.gz'  mcp-agent-mail
install_tool beads_rust                   'br-*-darwin_arm64.tar.gz'                    br
install_tool coding_agent_session_search  'cass-darwin-arm64.tar.gz'                    cass
install_tool destructive_command_guard    'dcg-aarch64-apple-darwin.tar.xz'             dcg
install_tool coding_agent_account_manager 'caam_*_darwin_arm64.tar.gz'                  caam
install_tool cass_memory_system           'cass-memory-macos-arm64'                     cass-memory

# ubs: plain bash script + modules/, no release binary — shallow clone + symlink
if [[ $FORCE -eq 0 ]] && command -v ubs >/dev/null; then
  echo "--- ubs: already installed, skipping"
  skipped+=(ubs)
else
  echo "--- ubs: cloning"
  rm -rf "$UBS_DIR"
  if git clone --depth 1 https://github.com/Dicklesworthstone/ultimate_bug_scanner "$UBS_DIR"; then
    ln -sf "$UBS_DIR/ubs" "$BIN_DIR/ubs"
    echo "    installed -> $BIN_DIR/ubs (symlink)"
    installed+=(ubs)
  else
    echo "    FAILED: clone"
    failed+=(ubs)
  fi
fi

echo
echo "=== Summary ==="
echo "installed: ${installed[*]:-none}"
echo "skipped:   ${skipped[*]:-none}"
echo "failed:    ${failed[*]:-none}"
echo
echo "Post-install wiring NOT done by this script (see each tool's README):"
echo "  - dcg: register Claude Code hook in ~/.claude/settings.json"
echo "  - mcp-agent-mail: register as MCP server with your agent CLIs"
[[ ":$PATH:" == *":$BIN_DIR:"* ]] || echo "  - add $BIN_DIR to PATH"
[[ ${#failed[@]} -eq 0 ]] || exit 1

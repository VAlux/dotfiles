#!/usr/bin/env bash
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_SRC="$DOTFILES_DIR/claude"
CLAUDE_DST="$HOME/.claude"
NVIM_SRC="$DOTFILES_DIR/nvim"
NVIM_DST="$HOME/.config/nvim"
GHOSTTY_SRC="$DOTFILES_DIR/ghostty"
GHOSTTY_DST="$HOME/.config/ghostty"
TUIOS_SRC="$DOTFILES_DIR/tuios"
# tuios uses the OS config dir: ~/Library/Application Support on macOS, $XDG_CONFIG_HOME elsewhere
if command -v tuios >/dev/null 2>&1; then
  TUIOS_DST="$(dirname "$(tuios config path)")"
elif [[ "$(uname)" == "Darwin" ]]; then
  TUIOS_DST="$HOME/Library/Application Support/tuios"
else
  TUIOS_DST="${XDG_CONFIG_HOME:-$HOME/.config}/tuios"
fi
REX_SRC="$DOTFILES_DIR/rex"
REX_DST="$HOME/.config/rex"

# Colours
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log()    { echo -e "${GREEN}[bootstrap]${NC} $*"; }
warn()   { echo -e "${YELLOW}[bootstrap]${NC} $*"; }

# Back up an existing regular file before replacing it
backup_if_file() {
  local target="$1"
  if [[ -e "$target" && ! -L "$target" ]]; then
    local backup="${target}.bak.$(date +%Y%m%d%H%M%S)"
    warn "Backing up existing file: $target → $backup"
    mv "$target" "$backup"
  fi
}

# Create a symlink, backing up any plain file that's in the way
make_link() {
  local src="$1"
  local dst="$2"

  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    log "Already linked: $dst"
    return
  fi

  backup_if_file "$dst"
  ln -sf "$src" "$dst"
  log "Linked: $dst → $src"
}

# Install jq with whichever package manager this machine has
install_jq() {
  local sudo=""
  [[ "$EUID" -eq 0 ]] || sudo="sudo"
  if command -v brew >/dev/null 2>&1; then
    brew install jq
  elif command -v apt-get >/dev/null 2>&1; then
    $sudo apt-get update && $sudo apt-get install -y jq
  elif command -v dnf >/dev/null 2>&1; then
    $sudo dnf install -y jq
  elif command -v pacman >/dev/null 2>&1; then
    $sudo pacman -S --noconfirm jq
  else
    warn "No supported package manager found (brew, apt-get, dnf or pacman)"
    return 1
  fi
}

# The status line script and the settings merge below both need jq
if ! command -v jq >/dev/null 2>&1; then
  log "jq not found, installing it..."
  if ! install_jq || ! command -v jq >/dev/null 2>&1; then
    warn "Could not install jq: install it yourself and run this again"
    exit 1
  fi
fi

mkdir -p "$CLAUDE_DST"

# ── settings.json (merged from template — contains $HOME path) ───────────────
# Keeps whatever this machine already has (plugins, hooks, permissions); the
# template only fills in missing keys, except statusLine, which it always sets.
SETTINGS_DST="$CLAUDE_DST/settings.json"
template="$(sed "s|__HOME__|$HOME|g" "$CLAUDE_SRC/settings.json.template")"
if [[ -s "$SETTINGS_DST" ]]; then
  if ! current="$(jq -S . "$SETTINGS_DST")"; then
    warn "Not valid JSON, left alone: $SETTINGS_DST"
    exit 1
  fi
  merged="$(jq --argjson t "$template" '($t * .) + {statusLine: $t.statusLine}' "$SETTINGS_DST")"
  if [[ "$(jq -S . <<<"$merged")" == "$current" ]]; then
    log "Already up to date: $SETTINGS_DST"
  else
    settings_backup="${SETTINGS_DST}.bak.$(date +%Y%m%d%H%M%S)"
    cp "$SETTINGS_DST" "$settings_backup"
    warn "Backed up: $SETTINGS_DST → $settings_backup"
    printf '%s\n' "$merged" > "$SETTINGS_DST"
    log "Merged into: $SETTINGS_DST"
  fi
else
  printf '%s\n' "$template" > "$SETTINGS_DST"
  log "Generated: $SETTINGS_DST"
fi

# ── symlinked files ──────────────────────────────────────────────────────────
make_link "$CLAUDE_SRC/keybindings.json"        "$CLAUDE_DST/keybindings.json"
make_link "$CLAUDE_SRC/statusline-command.sh"   "$CLAUDE_DST/statusline-command.sh"

log "Done. Claude Code config is in sync."

# Codex uses Python's standard TOML parser to merge the tracked config.
if command -v codex >/dev/null 2>&1; then
  for codex_python in python3 python3.11 python3.12 python3.13 python3.14; do
    if "$codex_python" -c 'import tomllib' 2>/dev/null; then
      "$codex_python" "$DOTFILES_DIR/codex/install-config.py"
      break
    fi
  done
  if ! "$codex_python" -c 'import tomllib' 2>/dev/null; then
    warn "Codex config requires Python 3.11 or newer"
  fi
fi

# ════════════════════════════════════════════════════════════════════════════
# Neovim
# ════════════════════════════════════════════════════════════════════════════

# Symlink the whole config directory so new plugin files are tracked automatically
if [[ -d "$NVIM_DST" && ! -L "$NVIM_DST" ]]; then
  nvim_backup="$NVIM_DST.bak.$(date +%Y%m%d%H%M%S)"
  warn "Backing up existing directory: $NVIM_DST → $nvim_backup"
  mv "$NVIM_DST" "$nvim_backup"
fi
mkdir -p "$(dirname "$NVIM_DST")"
make_link "$NVIM_SRC" "$NVIM_DST"

# pack/ is excluded from dotfiles — clone manually-managed plugins if absent
COPILOT_DIR="$NVIM_SRC/pack/github/start/copilot.vim"
if [[ ! -d "$COPILOT_DIR" ]]; then
  log "Cloning copilot.vim..."
  mkdir -p "$NVIM_SRC/pack/github/start"
  git clone --depth 1 https://github.com/github/copilot.vim "$COPILOT_DIR"
else
  log "copilot.vim already present: $COPILOT_DIR"
fi

log "Done. Neovim config is in sync."

# ════════════════════════════════════════════════════════════════════════════
# Font (used by Ghostty and Rex)
# ════════════════════════════════════════════════════════════════════════════
font_installed() {
  local found
  found="$(find "$HOME/Library/Fonts" /Library/Fonts "$HOME/.local/share/fonts" \
    "$HOME/.fonts" /usr/share/fonts /usr/local/share/fonts \
    -name 'IosevkaNerdFontMono-Regular.*' 2>/dev/null || true)"
  [[ -n "$found" ]]
}

# Homebrew on macOS; anywhere else, or if that fails, the Nerd Fonts release
install_font() {
  local dir="$HOME/.local/share/fonts" tmp ok=1
  if [[ "$(uname)" == "Darwin" ]]; then
    dir="$HOME/Library/Fonts"
    if command -v brew >/dev/null 2>&1 && brew install --cask font-iosevka-nerd-font; then
      return 0
    fi
  fi

  tmp="$(mktemp -d)" || return 1
  if curl -fL --progress-bar -o "$tmp/font.tar.xz" \
      https://github.com/ryanoasis/nerd-fonts/releases/latest/download/Iosevka.tar.xz \
    && tar -xJf "$tmp/font.tar.xz" -C "$tmp" \
    && mkdir -p "$dir" \
    && mv "$tmp"/IosevkaNerdFontMono-*.ttf "$dir/"; then
    ok=0
  fi
  rm -rf "$tmp"
  if [[ "$ok" -eq 0 ]] && command -v fc-cache >/dev/null 2>&1; then fc-cache -f "$dir" || true; fi
  return "$ok"
}

if font_installed; then
  log "Font already installed: Iosevka Nerd Font Mono"
else
  log "Installing Iosevka Nerd Font Mono (a download of about 90 MB)..."
  if install_font; then
    log "Installed font: Iosevka Nerd Font Mono"
  else
    warn "Could not install Iosevka Nerd Font Mono: get it from https://www.nerdfonts.com"
  fi
fi

# ════════════════════════════════════════════════════════════════════════════
# Ghostty
# ════════════════════════════════════════════════════════════════════════════
mkdir -p "$GHOSTTY_DST"
make_link "$GHOSTTY_SRC/config" "$GHOSTTY_DST/config"

log "Done. Ghostty config is in sync."

# ════════════════════════════════════════════════════════════════════════════
# TUIOS
# ════════════════════════════════════════════════════════════════════════════
mkdir -p "$TUIOS_DST"
make_link "$TUIOS_SRC/config.toml" "$TUIOS_DST/config.toml"

log "Done. TUIOS config is in sync."

# ════════════════════════════════════════════════════════════════════════════
# Rex
# ════════════════════════════════════════════════════════════════════════════
mkdir -p "$REX_DST"
make_link "$REX_SRC/init.lua" "$REX_DST/init.lua"

if [[ "$(uname)" == "Darwin" ]]; then
  "$REX_SRC/macos-preferences.sh"
  log "Set Rex app preferences (restart Rex if its look hasn't changed)"
fi

# A running Rex server reads the file only when told to
if command -v rex >/dev/null 2>&1; then
  rex --autostart=false config reload >/dev/null 2>&1 \
    || warn "Rex didn't reload its config: run 'rex config reload' once it's running"
fi

log "Done. Rex config is in sync."

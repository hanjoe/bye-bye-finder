#!/usr/bin/env bash
# bye-bye-finder installer: builds the Swift helper and symlinks the yazi config.
# Safe to re-run. Existing files are moved to <name>.bak.<timestamp>, never deleted.
#
#   YAZI_CONFIG_HOME  target yazi config dir (default ~/.config/yazi)
#   BIN_DIR           where yazi-dnd is installed (default ~/.local/bin)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${YAZI_CONFIG_HOME:-$HOME/.config/yazi}"
BIN="${BIN_DIR:-$HOME/.local/bin}"
STAMP="$(date +%Y%m%d-%H%M%S)"

[ "$(uname)" = Darwin ] || { echo "macOS only" >&2; exit 1; }

# 1. helper binary
command -v swiftc >/dev/null || { echo "swiftc missing: run xcode-select --install" >&2; exit 1; }
mkdir -p "$BIN"
swiftc -O "$REPO/helper/yazi-dnd.swift" -o "$BIN/yazi-dnd"
echo "built   $BIN/yazi-dnd"

# 2. config links
link() { # link <repo path> <target path>
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then
    echo "ok      $dst"; return
  fi
  if [ -e "$dst" ] || [ -L "$dst" ]; then
    mv "$dst" "$dst.bak.$STAMP"; echo "backup  $dst -> $dst.bak.$STAMP"
  fi
  ln -s "$src" "$dst"; echo "linked  $dst"
}
link "$REPO/yazi/keymap.toml" "$CONF/keymap.toml"
link "$REPO/yazi/init.lua"    "$CONF/init.lua"
for p in "$REPO"/yazi/plugins/*.yazi; do
  link "$p" "$CONF/plugins/$(basename "$p")"
done

# 3. dependency check (informational)
missing=()
for t in yazi pngpaste magick exiftool zoxide fzf fd rg lazygit nvim rex; do
  command -v "$t" >/dev/null || missing+=("$t")
done
[ ${#missing[@]} -eq 0 ] || echo "missing tools (optional, per feature): ${missing[*]}  -> brew install ..."

cat <<MSG

Done. Optional: make \`y\` leave your shell in yazi's last folder:
  echo 'source $REPO/shell/y.zsh' >> ~/.zshrc
Restart yazi to load the changes.
MSG

#!/usr/bin/env bash
# bye-bye-finder installer: builds the Swift helper and symlinks the yazi config.
# Safe to re-run. Existing files are moved to <name>.bak.<timestamp>, never deleted.
#
#   ./install.sh                 build helper, link keymap + init.lua + plugins into ~/.config/yazi
#   ./install.sh --deps          also `brew bundle` the Brewfile first
#   ./install.sh --plugins-only  you already have a yazi config: link only plugins + build helper,
#                                and print what to add to your keymap.toml / init.lua
#   ./install.sh --uninstall     remove the links and the helper this script created
#
# Environment:
#   YAZI_CONFIG_HOME  target yazi config dir (default ~/.config/yazi)
#   BIN_DIR           where yazi-dnd is installed (default ~/.local/bin)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF="${YAZI_CONFIG_HOME:-$HOME/.config/yazi}"
BIN="${BIN_DIR:-$HOME/.local/bin}"
STAMP="$(date +%Y%m%d-%H%M%S)"
MIN_YAZI="25.12.29"

DEPS=0 PLUGINS_ONLY=0 UNINSTALL=0
for a in "$@"; do
  case "$a" in
    --deps) DEPS=1 ;;
    --plugins-only) PLUGINS_ONLY=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help) sed -n '2,13p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $a (see --help)" >&2; exit 2 ;;
  esac
done

[ "$(uname)" = Darwin ] || { echo "macOS only" >&2; exit 1; }

LINKS=()
if [ "$PLUGINS_ONLY" = 0 ]; then
  LINKS+=("$REPO/yazi/keymap.toml|$CONF/keymap.toml" "$REPO/yazi/init.lua|$CONF/init.lua")
fi
for p in "$REPO"/yazi/plugins/*.yazi; do
  LINKS+=("$p|$CONF/plugins/$(basename "$p")")
done
LINKS+=("$REPO/shell/dragout|$BIN/dragout")

# ── uninstall ────────────────────────────────────────────────────────────────
if [ "$UNINSTALL" = 1 ]; then
  for pair in "$REPO/yazi/keymap.toml|$CONF/keymap.toml" "$REPO/yazi/init.lua|$CONF/init.lua" "${LINKS[@]}"; do
    dst="${pair#*|}"; src="${pair%%|*}"
    if [ -L "$dst" ] && [ "$(readlink "$dst")" = "$src" ]; then rm "$dst"; echo "removed $dst"; fi
  done
  [ -e "$BIN/yazi-dnd" ] && rm "$BIN/yazi-dnd" && echo "removed $BIN/yazi-dnd"
  baks=$(ls -d "$CONF"/*.bak.* "$CONF"/plugins/*.bak.* 2>/dev/null || true)
  [ -z "$baks" ] || { echo "backups of your old files (restore by renaming):"; echo "$baks"; }
  exit 0
fi

# ── 0. dependencies ──────────────────────────────────────────────────────────
if [ "$DEPS" = 1 ]; then
  command -v brew >/dev/null || { echo "Homebrew missing: https://brew.sh" >&2; exit 1; }
  brew bundle --file="$REPO/Brewfile"
fi

fail=0
command -v swiftc >/dev/null || { echo "MISSING (required) swiftc: run  xcode-select --install" >&2; fail=1; }
if command -v yazi >/dev/null; then
  have="$(yazi --version | sed -n 's/.*Version: *\([0-9][0-9.]*\).*/\1/p' | head -1)"
  if [ -n "$have" ] && [ "$(printf '%s\n%s\n' "$MIN_YAZI" "$have" | sort -V | head -1)" != "$MIN_YAZI" ]; then
    echo "yazi $have is older than $MIN_YAZI: upgrade with  brew upgrade yazi" >&2; fail=1
  fi
else
  echo "MISSING (required) yazi: brew install yazi" >&2; fail=1
fi
[ "$fail" = 0 ] || exit 1

# ── 1. helper binary ─────────────────────────────────────────────────────────
mkdir -p "$BIN"
swiftc -O "$REPO/helper/yazi-dnd.swift" -o "$BIN/yazi-dnd"
echo "built   $BIN/yazi-dnd"

# ── 2. config links ──────────────────────────────────────────────────────────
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
for pair in "${LINKS[@]}"; do link "${pair%%|*}" "${pair#*|}"; done

case ":$PATH:" in *":$BIN:"*) ;; *) echo "note: $BIN is not on your PATH; add it to use the \`dragout\` command" ;; esac

# ── 3. optional tools, per feature ───────────────────────────────────────────
echo
echo "Optional tools:"
check() { # check <tool> <what it enables>
  if command -v "$1" >/dev/null; then printf '  ok       %-10s %s\n' "$1" "$2"
  else printf '  missing  %-10s %s\n' "$1" "$2"; fi
}
check pngpaste  "Ctrl-p: paste image-only clipboards"
check magick    "e i: image convert / resize"
check exiftool  "e i: strip metadata"
check zoxide    "Z jump + learning"
check fzf       "z jump"
check fd        "s search"
check rg        "S search"
check lazygit   "e g (Rex split)"
check nvim      "e n (Rex split)"
check rex       "e t / e g / e n, drops via Rex"
echo "  (sips, qlmanage, open ship with macOS)  Install the missing ones with: ./install.sh --deps"

# ── 4. next steps ────────────────────────────────────────────────────────────
echo
if [ "$PLUGINS_ONLY" = 1 ]; then
  cat <<MSG
Plugins are linked. Add the key bindings to your own config:
  cat '$REPO/yazi/keymap.toml' >> '$CONF/keymap.toml'    # review for key clashes first
and, to let yazi feed zoxide, add this line to '$CONF/init.lua':
  require("zoxide"):setup { update_db = true }
MSG
fi
cat <<MSG
Optional: make \`y\` leave your shell in yazi's last folder:
  echo 'source "$REPO/shell/y.zsh"' >> ~/.zshrc
Restart yazi to load the changes. Press e or g in yazi to see the new keys.
MSG

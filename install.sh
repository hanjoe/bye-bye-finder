#!/usr/bin/env bash
# bye-bye-finder installer: builds the drag & drop helper and links the yazi config.
# Safe to re-run. Files it replaces are moved to <name>.bak.<timestamp>, never deleted.
#
#   ./install.sh                 build the helper, link keymap, init.lua and plugins into ~/.config/yazi
#   ./install.sh --deps          first install yazi and the optional tools with Homebrew (see Brewfile)
#   ./install.sh --shell         also set up your shell: the `y` command and `dragout` (edits ~/.zshrc)
#   ./install.sh --plugins-only  keep your own yazi keymap.toml and init.lua, link only the plugins
#   ./install.sh --uninstall     remove bye-bye-finder again and put back the config files you had before
#   ./install.sh --uninstall --deps
#                                also remove the Homebrew packages that --deps installed (and their data);
#                                tools you had before are never removed
#
# Environment:
#   YAZI_CONFIG_HOME  yazi config dir (default ~/.config/yazi)
#   BIN_DIR           where yazi-dnd and dragout go (default ~/.local/bin)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
CONF="${YAZI_CONFIG_HOME:-$HOME/.config/yazi}"
BIN="${BIN_DIR:-$HOME/.local/bin}"
STAMP="$(date +%Y%m%d-%H%M%S)"
MIN_YAZI="25.12.29"
MARK_BEGIN="# >>> bye-bye-finder >>>"
MARK_END="# <<< bye-bye-finder <<<"
ORIG_PATH="$PATH"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/bye-bye-finder"
RECORD="$STATE_DIR/brew-installed.txt"   # "brew <name>" / "cask <name>" lines that --deps installed
HOMEBREW_INSTALL='/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'

usage() { awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]:-$0}"; }

DEPS=0 SHELL_SETUP=0 PLUGINS_ONLY=0 UNINSTALL=0
for a in "$@"; do
  case "$a" in
    --deps) DEPS=1 ;;
    --shell) SHELL_SETUP=1 ;;
    --plugins-only) PLUGINS_ONLY=1 ;;
    --uninstall) UNINSTALL=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $a (see --help)" >&2; exit 2 ;;
  esac
done

[ "$(uname)" = Darwin ] || { echo "bye-bye-finder is for macOS only." >&2; exit 1; }

# The startup file of the user's login shell, or empty for shells we don't edit.
shell_rc() {
  case "$(basename "${SHELL:-/bin/zsh}")" in
    zsh) echo "${ZDOTDIR:-$HOME}/.zshrc" ;;
    bash) echo "$HOME/.bash_profile" ;;
    *) echo "" ;;
  esac
}

remove_shell_block() { # remove_shell_block <file>
  if [ -f "$1" ] && grep -qF "$MARK_BEGIN" "$1"; then
    sed -i '' "/$MARK_BEGIN/,/$MARK_END/d" "$1"
    return 0
  fi
  return 1
}

# Everything this script links: "<repo path>|<target path>". Never empty (bash 3.2 + set -u).
LINKS=()
if [ "$PLUGINS_ONLY" = 0 ]; then
  LINKS+=("$REPO/yazi/keymap.toml|$CONF/keymap.toml" "$REPO/yazi/init.lua|$CONF/init.lua")
fi
for p in "$REPO"/yazi/plugins/*.yazi; do
  LINKS+=("$p|$CONF/plugins/$(basename "$p")")
done
LINKS+=("$REPO/shell/dragout|$BIN/dragout")

# ── 0. prerequisites ─────────────────────────────────────────────────────────
# Homebrew may be installed without being on PATH yet (its installer prints extra steps).
# BBF_BREW overrides where to look; "none" pretends there is no Homebrew (used by tests).
BREW="" BREW_NOT_ON_PATH=0
if [ -z "${BBF_BREW:-}" ] && command -v brew >/dev/null 2>&1; then
  BREW="$(command -v brew)"
else
  for b in ${BBF_BREW:-/opt/homebrew/bin/brew /usr/local/bin/brew}; do
    if [ -x "$b" ]; then BREW="$b"; BREW_NOT_ON_PATH=1; eval "$("$b" shellenv)"; break; fi
  done
fi

# ── uninstall ────────────────────────────────────────────────────────────────
# A link is ours if it points into this folder, or if it is broken and pointed into a
# bye-bye-finder folder (the folder was deleted, or this script runs from a download).
is_our_link() { # is_our_link <path> <expected target>
  [ -L "$1" ] || return 1
  local t; t="$(readlink "$1")"
  [ "$t" = "$2" ] && return 0
  if [ ! -e "$1" ]; then case "$t" in *bye-bye-finder*) return 0 ;; esac; fi
  return 1
}

unlink_and_restore() { # unlink_and_restore <path> <expected target>
  is_our_link "$1" "$2" || return 0
  rm "$1"; echo "removed  $1"
  local newest; newest="$(ls -d "$1".bak.* 2>/dev/null | sort | tail -1 || true)"
  if [ -n "$newest" ]; then mv "$newest" "$1"; echo "restored $1 (the version you had before)"; fi
  return 0
}

uninstall_deps() {
  if [ ! -s "$RECORD" ]; then
    echo "Homebrew: this installer did not add any packages on this Mac, so none are removed."
    return 0
  fi
  if [ -z "$BREW" ]; then
    echo "Homebrew not found; these were installed by bye-bye-finder: $(tr '\n' ' ' < "$RECORD")"
    return 0
  fi
  local kind name flag
  while read -r kind name; do
    [ -n "${name:-}" ] || continue
    flag="--formula"; [ "$kind" = cask ] && flag="--cask"
    if "$BREW" list "$flag" "$name" >/dev/null 2>&1; then
      if "$BREW" uninstall "$flag" "$name" >/dev/null 2>&1; then
        echo "removed  $name (Homebrew)"
      else
        echo "kept     $name (another Homebrew package needs it)"
        continue
      fi
    fi
    # data these tools keep in your home folder
    case "$name" in
      yazi) rm -rf "$HOME/.local/state/yazi" "${TMPDIR:-/tmp}/yazi"; echo "removed  yazi's history and preview cache" ;;
      zoxide) rm -rf "$HOME/Library/Application Support/zoxide"; echo "removed  zoxide's list of visited folders" ;;
    esac
  done < "$RECORD"
  rm -f "$RECORD"; rmdir "$STATE_DIR" 2>/dev/null || true
  echo "Libraries those tools needed may still be installed. Remove the unused ones with:  brew autoremove"
}

if [ "$UNINSTALL" = 1 ]; then
  unlink_and_restore "$CONF/keymap.toml" "$REPO/yazi/keymap.toml"
  unlink_and_restore "$CONF/init.lua" "$REPO/yazi/init.lua"
  for l in "$CONF"/plugins/*.yazi; do
    unlink_and_restore "$l" "$REPO/yazi/plugins/$(basename "$l")"
  done
  unlink_and_restore "$BIN/dragout" "$REPO/shell/dragout"
  if [ -e "$BIN/yazi-dnd" ]; then rm "$BIN/yazi-dnd"; echo "removed  $BIN/yazi-dnd"; fi
  rc="$(shell_rc)"
  if [ -n "$rc" ] && remove_shell_block "$rc"; then echo "removed  the bye-bye-finder lines from $rc"; fi
  if [ -e "${TMPDIR:-/tmp}/yazi-dnd" ] || [ -e /tmp/yazi-dnd.log ] || [ -e "${TMPDIR:-/tmp}/yazi-dnd-build.log" ]; then
    rm -rf "${TMPDIR:-/tmp}/yazi-dnd"; rm -f /tmp/yazi-dnd.log "${TMPDIR:-/tmp}/yazi-dnd-build.log"
    echo "removed  the helper's temporary files and log"
  fi
  if [ "$DEPS" = 1 ]; then uninstall_deps; fi
  rmdir "$CONF/plugins" "$CONF" 2>/dev/null || true   # only if nothing else is left in them
  baks="$(ls -d "$CONF"/*.bak.* "$CONF"/plugins/*.bak.* 2>/dev/null || true)"
  if [ -n "$baks" ]; then echo "Older backups are still there (rename to restore, or delete):"; echo "$baks" | sed 's/^/  /'; fi
  echo
  if [ "$DEPS" = 1 ]; then
    echo "Homebrew and Apple's Command Line Tools stay installed, other programs use them too."
  elif [ -s "$RECORD" ]; then
    echo "yazi and the other tools stay installed. To remove the ones this installer added:  ./install.sh --uninstall --deps"
  else
    echo "yazi and your other tools stay installed."
  fi
  if [ -d "$REPO/helper" ] && [ -f "$REPO/install.sh" ]; then echo "Last step, delete this folder:  rm -rf '$REPO'"; fi
  exit 0
fi


need_homebrew() {
  cat >&2 <<MSG

Homebrew is not installed. It is the usual way to install command-line tools on a Mac.
  1. Install it (asks for your Mac password):
       $HOMEBREW_INSTALL
  2. Run this installer again:  ./install.sh --deps --shell
MSG
  exit 1
}

# /usr/bin/swiftc exists on every Mac, but it is only a stub until Apple's developer tools
# are installed (running it opens an install dialog), so ask xcode-select instead.
if ! { xcode-select -p >/dev/null 2>&1 && xcrun --find swiftc >/dev/null 2>&1; }; then
  cat >&2 <<MSG
Apple's Command Line Tools are not installed. They are needed to build the small drag & drop helper.
  1. Run:  xcode-select --install
  2. Click "Install" in the dialog and wait until it is done (a few minutes).
  3. Run this installer again.
MSG
  exit 1
fi

brewfile_entries() { sed -nE 's/^[[:space:]]*(brew|cask)[[:space:]]+"([^"]+)".*/\1 \2/p' "$REPO/Brewfile"; }
is_installed() { # is_installed <brew|cask> <name>
  if [ "$1" = cask ]; then "$BREW" list --cask "$2" >/dev/null 2>&1; else "$BREW" list --formula "$2" >/dev/null 2>&1; fi
}

if [ "$DEPS" = 1 ]; then
  [ -n "$BREW" ] || need_homebrew
  missing_before="$(brewfile_entries | while read -r kind name; do is_installed "$kind" "$name" || echo "$kind $name"; done)"
  echo "Installing yazi and the optional tools with Homebrew (this can take a while)…"
  "$BREW" bundle --file="$REPO/Brewfile" || echo "Some Homebrew packages failed to install (see above). Continuing." >&2
  # remember what this run added, so that --uninstall --deps removes exactly that
  if [ -n "$missing_before" ]; then
    mkdir -p "$STATE_DIR"
    echo "$missing_before" | while read -r kind name; do
      [ -n "${name:-}" ] || continue
      if is_installed "$kind" "$name" && ! grep -qxF "$kind $name" "$RECORD" 2>/dev/null; then
        echo "$kind $name" >> "$RECORD"
      fi
    done
  fi
fi

if command -v yazi >/dev/null 2>&1; then
  have="$(yazi --version | sed -n 's/.*Version: *\([0-9][0-9.]*\).*/\1/p' | head -1)"
  if [ -n "$have" ] && [ "$(printf '%s\n%s\n' "$MIN_YAZI" "$have" | sort -V | head -1)" != "$MIN_YAZI" ]; then
    echo "yazi $have is too old (need $MIN_YAZI or newer). Update it:  brew upgrade yazi" >&2
    exit 1
  fi
else
  echo "yazi is not installed." >&2
  [ -n "$BREW" ] || need_homebrew
  echo "  Run:  ./install.sh --deps --shell     (or just: brew install yazi)" >&2
  exit 1
fi

# ── 1. helper binary ─────────────────────────────────────────────────────────
mkdir -p "$BIN"
LOG="${TMPDIR:-/tmp}/yazi-dnd-build.log"
echo "Building the drag & drop helper (takes about a minute)…"
if swiftc -O -swift-version 5 "$REPO/helper/yazi-dnd.swift" -o "$BIN/yazi-dnd" >"$LOG" 2>&1; then
  echo "built   $BIN/yazi-dnd"
else
  grep -E "error" "$LOG" | head -10 >&2 || true
  echo "Building the helper failed (full log: $LOG)." >&2
  echo "Updating Apple's Command Line Tools usually fixes this: System Settings > General > Software Update." >&2
  exit 1
fi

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

if [ "$BIN" != "$HOME/.local/bin" ]; then
  echo "note: the yazi plugins look for the helper in ~/.local/bin; add  export YAZI_DND=\"$BIN/yazi-dnd\"  to your shell"
fi

# ── 3. shell setup (--shell) ─────────────────────────────────────────────────
shell_lines() {
  if [ "$BREW_NOT_ON_PATH" = 1 ]; then echo "eval \"\$($BREW shellenv)\""; fi
  case ":$ORIG_PATH:" in *":$BIN:"*) ;; *) echo "export PATH=\"$BIN:\$PATH\"" ;; esac
  echo "source \"$REPO/shell/y.zsh\""
}
if [ "$SHELL_SETUP" = 1 ]; then
  rc="$(shell_rc)"
  if [ -z "$rc" ]; then
    echo "Your shell ($SHELL) is not zsh or bash. Add these lines to its startup file yourself:"
    shell_lines | sed 's/^/  /'
  else
    remove_shell_block "$rc" || true
    { echo "$MARK_BEGIN"; shell_lines; echo "$MARK_END"; } >> "$rc"
    echo "shell   $rc (takes effect in new terminal windows)"
  fi
fi

# ── 4. optional tools, per feature ───────────────────────────────────────────
echo
echo "Optional tools:"
check() { # check <tool> <what it enables>
  if command -v "$1" >/dev/null 2>&1; then printf '  ok       %-9s %s\n' "$1" "$2"
  else printf '  missing  %-9s %s\n' "$1" "$2"; fi
}
check pngpaste "Ctrl-p pastes a copied image as a file"
check magick   "e i converts and resizes images"
check exiftool "e i strips photo metadata"
check zoxide   "Z jumps to folders you used before"
check fzf      "z finds files by name"
check fd       "s searches file names"
check rg       "S searches inside files"
check pdftoppm "PDF previews (poppler)"
check ffmpeg   "video previews"
check 7zz      "archive previews"
check lazygit  "e g (Rex only)"
check nvim     "e n (Rex only)"
if [ -n "${REX_BLOCK:-}" ]; then
  echo "  ok       Rex       running inside Rex: e t / e g / e n open panes next to yazi"
else
  echo "  -        Rex       not running inside Rex: e t opens a Terminal or iTerm window instead, e g / e n need Rex"
fi
echo "  (Quick Look, AirDrop, sips and the clipboard come with macOS.) Missing tools: ./install.sh --deps"

# ── 5. next steps ────────────────────────────────────────────────────────────
echo
if [ "$PLUGINS_ONLY" = 1 ]; then
  cat <<MSG
Plugins are linked. Add the key bindings to your own config:
  cat '$REPO/yazi/keymap.toml' >> '$CONF/keymap.toml'    # check for key clashes first
and, so that Z learns the folders you visit, add this line to '$CONF/init.lua':
  require("zoxide"):setup { update_db = true }
MSG
fi
if [ "$SHELL_SETUP" = 1 ]; then
  echo "Done. Open a new terminal window and type  y  to start."
else
  cat <<MSG
Done. Start yazi by typing  yazi
For the shorter \`y\` command (it also leaves your shell in the folder you quit in), run:
  ./install.sh --shell
MSG
fi

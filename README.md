# bye-bye-finder

Use [yazi](https://yazi-rs.github.io) instead of Finder on macOS, without giving up what Finder is good at:
a real clipboard, drag & drop with browsers and other apps, Quick Look, AirDrop/Share and quick image tools.
Built for the Rex terminal, most of it works in any terminal.

- **Copy / paste with other apps**: `y` puts files on the macOS clipboard; a single PNG/JPEG is pasted as the picture itself.
- **Drag out of yazi** (a chip with a big preview) into a browser, Slack, Finder, ... and **drop into yazi** (files, pasted screenshots).
- **`dragout`**: the same chip for any file or the clipboard's image, from the shell, neovim or any app that runs commands.
- **Quick Look, Reveal in Finder, Open with, AirDrop, Share menu.**
- **Image actions**: HEIC/PNG to JPG, WebP, resize, strip EXIF.
- **Rex splits** (terminal, lazygit, nvim next to yazi), bookmarks, "newest download", a `y` shell wrapper.

## Requirements

**Required**

| What | Version | Why | Install |
|---|---|---|---|
| macOS | tested on 27.2 | AppKit helper, `qlmanage`, `sips`, `open` | |
| [yazi](https://yazi-rs.github.io) | >= 25.12.29 (tested 26.9.1) | the file manager | `brew install yazi` |
| Xcode Command Line Tools | any recent | `swiftc` builds the drag & drop helper | `xcode-select --install` |

**Optional**, each only enables the listed keys

| Tool | Enables | Install |
|---|---|---|
| [Rex](https://superlogical.com/rex) terminal | `e t` `e g` `e n` splits; paste of screenshots as files (Rex saves them to a temp file and types the path) | from its vendor |
| pngpaste | `Ctrl-p` pastes an image-only clipboard as a file | `brew install pngpaste` |
| imagemagick | `e i` convert / resize (HEIC to JPG uses built-in `sips`) | `brew install imagemagick` |
| exiftool | `e i` strip metadata | `brew install exiftool` |
| zoxide, fzf | `Z` and `z` jumps; zoxide also learns folders you visit in yazi | `brew install zoxide fzf` |
| fd, ripgrep | yazi search `s` / `S` | `brew install fd ripgrep` |
| lazygit, neovim | `e g` / `e n` | `brew install lazygit neovim` |

Everything optional is in the [Brewfile](Brewfile): `brew bundle --file=Brewfile`, or let the installer do it.

## Install

```sh
git clone https://github.com/hanjoe/bye-bye-finder ~/repos/bye-bye-finder
cd ~/repos/bye-bye-finder
./install.sh --deps        # brew bundle + build helper + link config
```

Restart yazi. Press `e` or `g` to see the new keys.

The installer builds `~/.local/bin/yazi-dnd`, then symlinks `keymap.toml`, `init.lua` and the plugins into
`~/.config/yazi`. Anything it replaces is moved to `<name>.bak.<timestamp>`. It is safe to re-run, it checks your yazi
version and lists which optional tools are missing. Options: `--deps`, `--plugins-only`, `--uninstall`, `--help`.

**You already have a yazi config?** Use `./install.sh --plugins-only`. It links only the plugins and builds the helper,
then prints how to add the key bindings (`cat yazi/keymap.toml >> ~/.config/yazi/keymap.toml`, check for clashes first)
and the one `init.lua` line.

**Shell wrapper** (optional, `y` starts yazi and `cd`s your shell to where you quit):
`echo 'source ~/repos/bye-bye-finder/shell/y.zsh' >> ~/.zshrc`

**Uninstall:** `./install.sh --uninstall` removes the links and the helper and lists your backups.

**Permissions:** none needed in my testing; macOS asks nothing when the helper opens its panels.

## Keys

| Key | Action |
|---|---|
| `y` / `x` | Copy / cut to the macOS clipboard. A single PNG/JPEG also puts the **image content** on the clipboard, so browsers, chat and editors paste the picture; Finder still pastes the file |
| `Ctrl-p` | Paste files from the clipboard. If it only holds an image (e.g. browser "Copy Image"), it is saved as `pasted-<time>.png` |
| `g D` / `e d` | **Drag out**: a borderless chip with a large preview (Quick Look thumbnails for PDFs, documents, ...) opens under the mouse; press and drag it into a browser, Finder, Slack, ... Works on the selection (`Space`) or the hovered file; with several files the chip lists their names and the drag takes all of them, then clears the selection (like yank). It stays for more drops, and closes on `Esc`, a click elsewhere, or after ~8 s idle |
| `g P` / `e p` | **Drop in**: a prompt opens; drop files onto the terminal window or paste an image (Cmd+V), press Enter, and they are copied into the current folder. Pasted images become `pasted-<time>.png` |
| `e P` | Fallback drop panel (AppKit helper) for drags the terminal does not accept, e.g. browser images or links |
| `e q` / `Ctrl-q` | Quick Look |
| `e f` | Reveal in Finder |
| `e o` | Open with app (type the name) |
| `e a` / `e s` | AirDrop / Share menu |
| `e i` | Image actions: to JPG / PNG / WebP, resize 1600px / 50%, strip EXIF |
| `e t` / `e g` / `e n` | Rex split: terminal below / lazygit below / hovered file in nvim on the right |
| `g n` | Jump to the newest file in `~/Downloads` |
| `g r` `g k` `g m` `g p` `g i` | `~/repos`, Desktop (screenshots), Documents, Pictures, iCloud Drive |

Built in to yazi and kept: `d` move to Trash, `o`/`O` open / open with, `Z` zoxide jump, `z` fzf, `g t` Trash, `g d` Downloads.

## Drag out of other apps: `dragout`

`dragout` (linked into `~/.local/bin` by the installer) shows the same chip from anywhere:

```sh
dragout ~/Pictures/shot.png another.pdf   # these files
dragout                                   # no arguments: files or the image currently on the clipboard
```

The clipboard form is the generic way to drag an image preview out of an app that cannot start a drag itself:
copy the image there, run `dragout`, drag. Bind it to a key in whatever you use, for example in Neovim:

```lua
-- drag the file under the cursor (or the current buffer) out of nvim
vim.keymap.set("n", "<leader>fd", function()
  local f = vim.fn.fnamemodify(vim.fn.expand("<cfile>"), ":p")
  if vim.fn.filereadable(f) == 0 then f = vim.fn.expand("%:p") end
  vim.fn.jobstart({ "dragout", f }, { detach = true })
end, { desc = "Drag file out" })
```

`dragout` exits non-zero with a message when the clipboard has nothing to drag or a file is missing.
`yazi-dnd drag` takes the same arguments (`--clipboard`, `--check`).

## How drag & drop works

- **Into yazi** needs no extra window. Rex already takes files dropped on it and images pasted into it, and *types their
  paths* into the terminal (pasted images are first saved as `$TMPDIR/rex-clipboard-<uuid>.png`). yazi would read those
  keystrokes as commands, so `g P` opens a prompt that catches them and copies the files into the current folder
  (shell-escaped, quoted, `file://` and multi-file input are handled). Other terminals that type dropped paths
  should work the same for files; that is untested.
- **Out of yazi** needs the helper: a terminal cannot start a macOS drag, and I found no drag-out of files or images in
  Rex's docs or app. `yazi-dnd` opens a small floating chip under the mouse (`g D`); a drag has to start with a mouse
  press, so you drag from that chip.
- `e P` opens the helper's drop panel too, as a fallback for drags the terminal may not take (browser images, links).

## Layout

```
Brewfile                    optional dependencies
install.sh                  installer / uninstaller
yazi/keymap.toml            key bindings
yazi/init.lua               zoxide learns the folders you visit in yazi
yazi/plugins/tools.yazi     Quick Look, reveal, open with, receive drops, image actions, newest, Rex splits, share
yazi/plugins/dragdrop.yazi  talks to the helper for drag out (and the fallback drop panel)
yazi/plugins/sysclip.yazi   clipboard plugin (vendored + modified, AGPL-3.0, see License)
helper/yazi-dnd.swift       AppKit helper: drag chip, drop target, share sheet, AirDrop
shell/y.zsh                 `y` wrapper
shell/dragout               `dragout [file...]` command (chip for files or the clipboard)
```

## Troubleshooting

| Symptom | Check |
|---|---|
| A key shows a red "Failed" task | `YAZI_LOG=debug yazi`, then read `~/.local/state/yazi/yazi.log` |
| `g D` chip appears but dragging fails | Select with `Space` or hover a file first. Read `/tmp/yazi-dnd.log` (launch state, mouse presses, result of each drag). `YAZI_DND_IDLE=30` keeps the chip longer. It needs a physical mouse press on the Mac's screen: not while the screen is locked, not from a remote Rex client |
| `e t` / `e g` / `e n` do nothing | yazi must run inside Rex (`$REX_SESSION` and `$REX_BLOCK` set) and `rex` on your `PATH` |
| `Ctrl-p` says "No files in clipboard" | `brew install pngpaste` (only needed for image-only clipboards) |
| `e i` fails | `brew install imagemagick exiftool` |
| Helper not found | Run `./install.sh` again; the plugin expects `~/.local/bin/yazi-dnd` |
| Rebuild the helper by hand | `swiftc -O helper/yazi-dnd.swift -o ~/.local/bin/yazi-dnd` |

## Status

Tested on macOS 27.2 with yazi 26.9.1 in Rex. Receive (`g P`) was tested with typed and bracketed-pasted paths, not with
a real mouse drop. The drag chip was tested with synthesized mouse events into the helper's own drop panel (including
several drops from one chip, idle timeout, click-away) and rendered offscreen for several file types, not yet with a real
mouse into a browser or Finder. The Rex split actions and sending via AirDrop are not covered by tests. Issues and PRs welcome.

## Credits and third-party licenses

Only the clipboard plugin is vendored in this repo. Everything else is installed by whoever uses it (Homebrew or the
vendor), so those licenses do not change the license of this repo.

| Project | License | How it is used here |
|---|---|---|
| [yazi](https://github.com/sxyazi/yazi) | MIT | the file manager; the `y` shell wrapper is adapted from the [yazi docs](https://yazi-rs.github.io/docs/quick-start#shell-wrapper) |
| [clipboard.yazi](https://github.com/XYenon/clipboard.yazi) by XYenon and contributors | AGPL-3.0 | **vendored and modified** in `yazi/plugins/sysclip.yazi` |
| [pngpaste](https://github.com/jcsalterego/pngpaste) | BSD-2-Clause | called to paste image-only clipboards |
| [ImageMagick](https://imagemagick.org) | ImageMagick License | `magick` for image conversion and resizing |
| [ExifTool](https://exiftool.org) | Artistic-1.0-Perl or GPL-1.0+ | strips metadata |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | MIT | `Z` jumps, fed by `init.lua` |
| [fzf](https://github.com/junegunn/fzf) | MIT | `z` jumps |
| [fd](https://github.com/sharkdp/fd) | Apache-2.0 or MIT | yazi search |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Unlicense | yazi content search |
| [lazygit](https://github.com/jesseduffield/lazygit) | MIT | `e g` split |
| [Neovim](https://neovim.io) | Apache-2.0 | `e n` split |
| [Rex](https://superlogical.com/rex) | the vendor's terms | the terminal this was built for; not bundled |

macOS's own `sips`, `qlmanage`, `open` and `osascript` are called, and the helper links Apple's AppKit; none of that is redistributed.

## License

MIT, see [LICENSE](LICENSE). `yazi/plugins/sysclip.yazi` is a modified copy of
[XYenon/clipboard.yazi](https://github.com/XYenon/clipboard.yazi) at rev `4b4b6c5` and stays under the **AGPL-3.0**
(see its own `LICENSE`). Changes: image content on the clipboard for single PNG/JPEG, and paste of image-only clipboards.

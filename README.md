# bye-bye-finder

**Use yazi instead of Finder on your Mac, and keep everything Finder is good at.**

[yazi](https://yazi-rs.github.io) is a very fast file manager. It runs in a terminal window and you use it with the
keyboard: three columns, a preview of every file, no mouse needed. Out of the box it can't do much with the rest of
your Mac. You can't drag a picture into an email, paste a file into Slack or AirDrop something.
**bye-bye-finder adds exactly that.**

<p align="center">
  <img src="docs/yazi.png" width="860"
       alt="yazi showing the Downloads folder: folders on the left, files in the middle, a preview of the selected file on the right">
</p>

## What you can do

| You want to… | In yazi press… |
|---|---|
| copy files and paste them into Mail, Slack or a browser | `y`, then `Cmd`+`V` in the other app |
| copy a picture so that it pastes **as a picture** | `y` on a PNG or JPEG |
| drag files into another app | `g` `D`, then drag the card that appears |
| bring files in from Finder or a browser | `g` `P`, drop them on the terminal window, press `Enter` |
| save a copied image or screenshot as a file | `Ctrl`+`p` |
| look at a file in Quick Look | `Ctrl`+`q` |
| send with AirDrop, or share by Mail or Messages | `e` `a`, `e` `s` |
| show the file in Finder | `e` `f` |
| turn a photo into a JPG, PNG or WebP, make it smaller or remove its location data | `e` `i` |
| find the file you just downloaded | `g` `n` |

**Press `e` to see all Mac actions.** You don't have to remember anything:

<p align="center"><img src="docs/yazi-actions.png" width="860" alt="yazi with the action menu open at the bottom: Quick Look, Reveal in Finder, AirDrop, Drag out and more"></p>

Dragging uses a small card with a preview. It appears under your mouse when you press `g` `D`:

<p align="center"><img src="docs/drag-card.png" width="520" alt="Two drag cards: one with a photo, one with three files listed by name"></p>

## How files get in and out

<p align="center"><img src="docs/how-it-works.svg" width="860" alt="Diagram: from Finder or a browser, files reach yazi via the clipboard (Ctrl-p) or by dropping them on the terminal window (g P). From yazi, files go out via the clipboard (y, then Cmd+V), the drag card (g D), Quick Look (Ctrl-q) or AirDrop and Share (e a, e s)."></p>

## Install

### On a Mac without developer tools (about 20 minutes, mostly waiting)

1. Open **Terminal**: press `Cmd`+`Space`, type `Terminal`, press `Enter`.
2. Install Apple's developer tools. Paste this, press `Enter`, then click **Install** in the window that opens:
   ```sh
   xcode-select --install
   ```
3. Install [Homebrew](https://brew.sh), the usual way to install tools like yazi on a Mac. It asks for your Mac password:
   ```sh
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   ```
   Homebrew ends with "Next steps". You can follow them, but step 4 handles them for you.
4. Install yazi, the tools it uses and bye-bye-finder:
   ```sh
   git clone https://github.com/hanjoe/bye-bye-finder ~/bye-bye-finder
   ~/bye-bye-finder/install.sh --deps --shell
   ```
5. Open a **new** terminal window, type `y` and press `Enter`.

Keep the `~/bye-bye-finder` folder: yazi reads its settings from there.
Steps 2 and 3 need an administrator account. On a company Mac without one, ask IT for
"Xcode Command Line Tools" and "Homebrew".

### You already have Homebrew

```sh
git clone https://github.com/hanjoe/bye-bye-finder ~/bye-bye-finder
~/bye-bye-finder/install.sh --deps --shell
```

Without `--deps`, only yazi has to be installed already. The installer says which optional tools are missing.
If you already have your own yazi setup, use `--plugins-only`, then add the keys you want yourself.
Run `./install.sh --help` for all options.

## yazi in two minutes, if you know Finder

| In Finder you… | In yazi you press… |
|---|---|
| open a folder or file | `→` or `Enter` |
| go to the folder above | `←` |
| move up and down | `↑` `↓` |
| select several files | `Space` on each |
| copy, cut, paste | `y`, `x`, `p` |
| rename | `r` |
| make a new file or folder | `a`, then type the name (end it with `/` for a folder) |
| move to Trash | `d` |
| search by name, inside files, or filter the list | `s`, `S`, `f` |
| show hidden files | `.` |
| go back and forward | `H`, `L` |
| jump to a folder you used before | `Z` |
| go to Downloads, Desktop, Documents, Pictures, iCloud | `g` `d`, `g` `k`, `g` `m`, `g` `p`, `g` `i` |
| open a second tab | `t` `t` (switch with `1`, `2`, …) |
| close yazi | `q` |
| **see every key** | `~` |

## Which terminal app?

bye-bye-finder works in Apple's built-in **Terminal** app. It was built in [Rex](https://superlogical.com/rex),
which adds a few extras:

| | Rex | iTerm2, Ghostty | Terminal (built in) |
|---|---|---|---|
| copy and paste, drag out, Quick Look, AirDrop, image actions | ✓ | ✓ | ✓ |
| drop files in (`g` `P`) | ✓ | should work (not tested) | should work (not tested) |
| paste a screenshot at the `g` `P` prompt | ✓ | use `Ctrl`+`p` | use `Ctrl`+`p` |
| `e` `t`: terminal in this folder | pane below yazi | new window (iTerm2) | new window |
| `e` `g` lazygit, `e` `n` Neovim | pane next to yazi | – | – |

Pictures inside yazi's preview column depend on the terminal: iTerm2 and Ghostty show them, the built-in Terminal app
can't. Use Quick Look (`Ctrl`+`q`) there.

## Remove it again

| You want to… | Run |
|---|---|
| remove bye-bye-finder, keep yazi | `~/bye-bye-finder/install.sh --uninstall` |
| remove everything it installed | `~/bye-bye-finder/install.sh --uninstall --deps` |

- **`--uninstall`** removes the keys, the drag & drop helper and the lines it added to your shell settings. If you
  had yazi settings before, it puts them back.
- **`--uninstall --deps`** also removes yazi and the other tools, but only the ones this installer installed. Tools
  you already had stay.
- **Then delete the folder:** `rm -rf ~/bye-bye-finder`.
- **Already deleted the folder?** The same cleanup works straight from GitHub:
  ```sh
  curl -fsSL https://raw.githubusercontent.com/hanjoe/bye-bye-finder/main/install.sh | bash -s -- --uninstall --deps
  ```
- Homebrew and Apple's developer tools stay installed, other programs use them too.
  [Homebrew's uninstall guide](https://github.com/Homebrew/install#uninstall-homebrew) explains how to remove it.

## If something doesn't work

| Problem | What to do |
|---|---|
| `y` is not found | Open a new terminal window. If it still happens, run `~/bye-bye-finder/install.sh --shell`. |
| icons show as boxes or question marks | Install a Nerd Font: `brew install --cask font-jetbrains-mono-nerd-font`. Then pick "JetBrainsMono Nerd Font" in your terminal's settings (Terminal: Settings › Profiles › Text › Font). |
| a key says "… is not installed (brew install …)" | Run that command, or `~/bye-bye-finder/install.sh --deps`. |
| the installer says Apple's tools are missing | Run `xcode-select --install`, wait until it's done, run the installer again. |
| macOS asks whether your terminal may paste from other apps | Allow it: `Ctrl`+`p` and `dragout` read the clipboard. |
| the drag card appears but won't drag | Press the mouse on the card and move it a little. What happened is in `/tmp/yazi-dnd.log`. |
| anything else | Start yazi with `YAZI_LOG=debug yazi`, then look in `~/.local/state/yazi/yazi.log`. |

---

<details>
<summary><b>All keys added by bye-bye-finder</b></summary>

| Key | Action |
|---|---|
| `y` / `x` | Copy / cut. Also puts the files on the macOS clipboard. A single PNG or JPEG is put there as a picture, so other apps paste the image itself; Finder still pastes the file. |
| `Ctrl`+`p` | Paste files from the macOS clipboard. If it only holds a picture, it is saved as `pasted-<time>.png`. |
| `g` `D` or `e` `d` | Drag out: a card with a preview appears under the mouse. It takes the selected files (or the one under the cursor), lists their names, stays for more drops and closes on `Esc`, a click elsewhere or after 8 idle seconds. |
| `g` `P` or `e` `p` | Drop in: drop files on the terminal window (or paste a screenshot in Rex), press `Enter`. They are copied into the current folder. |
| `e` `P` | Drop panel: a small window to drop browser pictures or links on, for drags the terminal doesn't accept. |
| `e` `q` or `Ctrl`+`q` | Quick Look |
| `e` `f` | Reveal in Finder |
| `e` `o` | Open with an app you name |
| `e` `a` / `e` `s` | AirDrop / Share menu |
| `e` `i` | Image actions: to JPG, PNG or WebP; resize to 1600 px or 50 %; remove metadata. The original stays. |
| `e` `t` | Terminal in this folder (Rex: a pane below; Terminal and iTerm2: a new window) |
| `e` `g` / `e` `n` | Rex only: lazygit below / the file in Neovim on the right |
| `g` `n` | Newest file in Downloads |
| `g` `r`, `g` `k`, `g` `m`, `g` `p`, `g` `i` | `~/repos`, Desktop, Documents, Pictures, iCloud Drive |

yazi's own keys stay as they are; `~` shows all of them.
</details>

<details>
<summary><b><code>dragout</code>: the drag card for any app</b></summary>

`dragout` shows the same card from the command line, so other programs can use it too:

```sh
dragout ~/Pictures/shot.png notes.pdf   # these files
dragout                                 # what's on the clipboard: files, or a copied picture
```

The second form drags a picture out of an app that can't drag by itself: copy it there, run `dragout`, drag.
Example key for Neovim:

```lua
vim.keymap.set("n", "<leader>fd", function()
  local f = vim.fn.fnamemodify(vim.fn.expand("<cfile>"), ":p")
  if vim.fn.filereadable(f) == 0 then f = vim.fn.expand("%:p") end
  vim.fn.jobstart({ "dragout", f }, { detach = true })
end, { desc = "Drag file out" })
```
</details>

<details>
<summary><b>How it works</b></summary>

- **Copy and paste** use the macOS clipboard (via `osascript` and `pngpaste`).
- **Dropping in:** terminals don't hand dropped files to the program inside. They type the file's path instead, and
  yazi would read that as key presses. `g P` opens a prompt that catches the typed paths and copies the files.
  Rex also saves pasted screenshots to a temporary file and types its path, so those work the same way.
- **Dragging out:** a terminal can't start a macOS drag at all. The small helper `yazi-dnd` (built from
  `helper/yazi-dnd.swift` on your Mac by the installer) shows the card, and the drag starts from it.
- **Rex panes:** Rex sets `REX_BLOCK` in every terminal, and `rex split` then splits the pane yazi runs in.
- **Installer:** it builds the helper into `~/.local/bin`, links `yazi/` into `~/.config/yazi`, and with `--shell`
  adds a marked block to `~/.zshrc` (or `~/.bash_profile`). It moves files it replaces to `<name>.bak.<time>` and
  remembers what `--deps` installed, so `--uninstall` can undo exactly that.

```
Brewfile                    tools installed by --deps
install.sh                  installer and uninstaller
yazi/keymap.toml            the keys
yazi/init.lua               lets Z learn the folders you visit
yazi/plugins/tools.yazi     Quick Look, Finder, open with, drop in, image actions, newest download, Rex panes, share
yazi/plugins/dragdrop.yazi  drag out (and the drop panel)
yazi/plugins/sysclip.yazi   macOS clipboard (based on clipboard.yazi, AGPL-3.0)
helper/yazi-dnd.swift       the drag card, drop panel, Share and AirDrop
shell/y.zsh                 the y command (works in bash too)
shell/dragout               the dragout command
docs/                       pictures for this page; docs/tools/make-screenshots.sh redraws them from a demo folder
```
</details>

<details>
<summary><b>What has been tested</b></summary>

- Day-to-day use on macOS 27.2 (Apple Silicon) with yazi 26.9.1 in Rex: copy and paste, `g P` drops, dragging the
  card into other apps.
- The installer as on a new Mac: macOS's own bash 3.2, no Homebrew on the PATH or no Homebrew at all, an empty home
  folder, a folder name with a space, zsh and bash users, re-running, uninstalling (also after deleting the folder).
  Homebrew itself was replaced by a stand-in for these tests.
- The helper compiles for macOS 11 and newer, for Apple Silicon and Intel. It has only been run on Apple Silicon.
- Not tested yet: other terminals with a real mouse, Intel Macs, macOS versions before 27.
</details>

## Credits and third-party licenses

Only the clipboard plugin is copied into this repository. The tools are installed by whoever uses them, with Homebrew or
from their makers, so their licenses don't change the license of this repository.

| Project | License | Used for |
|---|---|---|
| [yazi](https://github.com/sxyazi/yazi) | MIT | the file manager; the `y` command is adapted from the [yazi docs](https://yazi-rs.github.io/docs/quick-start#shell-wrapper) |
| [clipboard.yazi](https://github.com/XYenon/clipboard.yazi) by XYenon and contributors | AGPL-3.0 | **copied and changed** in `yazi/plugins/sysclip.yazi` |
| [pngpaste](https://github.com/jcsalterego/pngpaste) | BSD-2-Clause | pasting a copied picture as a file |
| [ImageMagick](https://imagemagick.org) | ImageMagick License | image actions; drawing the README pictures |
| [ExifTool](https://exiftool.org) | Artistic-1.0-Perl or GPL-1.0+ | removing photo metadata |
| [zoxide](https://github.com/ajeetdsouza/zoxide), [fzf](https://github.com/junegunn/fzf), [lazygit](https://github.com/jesseduffield/lazygit), [jq](https://github.com/jqlang/jq) | MIT | `Z`, `z`, `e g`, JSON previews |
| [fd](https://github.com/sharkdp/fd) | Apache-2.0 or MIT | file name search |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | Unlicense | search inside files |
| [Neovim](https://neovim.io) | Apache-2.0 | `e n` |
| [Poppler](https://poppler.freedesktop.org) | GPL-2.0 or GPL-3.0 | PDF previews |
| [FFmpeg](https://ffmpeg.org) | GPL-3.0 or later (Homebrew build) | video previews |
| [7-Zip](https://www.7-zip.org) (`sevenzip`) | LGPL-2.1 and BSD-3-Clause | archive previews |
| [resvg](https://github.com/linebender/resvg) | MPL-2.0 | SVG previews |
| [Nerd Fonts](https://www.nerdfonts.com) | MIT; the icon sets keep their own licenses | file icons; screenshots use CaskaydiaCove Nerd Font |
| [D2](https://d2lang.com) | MPL-2.0 | the diagram; its sketch font is embedded in the SVG (SIL Open Font License) |
| [Catppuccin](https://github.com/catppuccin/catppuccin) | MIT | colours of the screenshots |
| [Rex](https://superlogical.com/rex) | the maker's terms | the terminal this was built in; not included |

macOS's own `sips`, `qlmanage`, `open` and `osascript` are used, and the helper uses Apple's AppKit. None of it is
copied here.

## License

MIT, see [LICENSE](LICENSE). `yazi/plugins/sysclip.yazi` is a changed copy of
[XYenon/clipboard.yazi](https://github.com/XYenon/clipboard.yazi) at version `4b4b6c5` and stays under the **AGPL-3.0**
(see its own `LICENSE`). Changes: a single PNG or JPEG is copied as a picture, a copied picture can be pasted as a
file, and a hint appears when `pngpaste` is missing.

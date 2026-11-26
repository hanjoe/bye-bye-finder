--- @since 25.12.29
-- Daily-driver helpers for macOS + Rex. One plugin, many actions:
--   plugin tools -- <action>
-- Actions: quicklook | reveal | openwith | receive | newest | image | term | nvim | lazygit | share | airdrop

local HOME = os.getenv("HOME")
local DND = os.getenv("YAZI_DND") or (HOME .. "/.local/bin/yazi-dnd")

-- Homebrew package for tools that are not part of macOS, for "not found" messages
local BREW_HINT = {
	magick = "imagemagick", exiftool = "exiftool", pngpaste = "pngpaste", lazygit = "lazygit", nvim = "neovim",
}

-- Selected files, or the hovered one; plus the cwd.
local get_ctx = ya.sync(function()
	local files = {}
	for _, f in pairs(cx.active.selected) do
		-- items are File objects (tostring() gives "File: 0x..."), take their url
		files[#files + 1] = tostring(f.url or f)
	end
	local hovered = cx.active.current.hovered and tostring(cx.active.current.hovered.url) or nil
	if #files == 0 and hovered then
		files[1] = hovered
	end
	return { files = files, hovered = hovered, cwd = tostring(cx.active.current.cwd) }
end)

local function notify(msg, level)
	ya.notify { title = "tools", content = msg, timeout = 4, level = level or "info" }
end

-- Run a command and return success, combined error text.
local function run(program, args, cwd)
	local cmd = Command(program):arg(args):stdout(Command.PIPED):stderr(Command.PIPED)
	if cwd then
		cmd = cmd:cwd(cwd)
	end
	local out, err = cmd:output()
	if not out then
		local name = program:match("[^/]+$") or program
		if BREW_HINT[name] then
			return false, name .. " is not installed (brew install " .. BREW_HINT[name] .. ")"
		end
		return false, name .. ": " .. tostring(err)
	end
	return out.status.success, (out.stderr ~= "" and out.stderr or out.stdout)
end

-- The drag & drop helper is built by install.sh; say so instead of failing silently.
local function have_helper()
	if fs.cha(Url(DND)) then return true end
	notify("Helper not found at " .. DND .. ". Run install.sh from the bye-bye-finder folder.", "error")
	return false
end

-- Start a long-lived GUI helper detached from yazi (a plain spawn dies with the task).
local function detach(program, args)
	local a = { "-c", 'nohup "$0" "$@" >/dev/null 2>&1 &', program }
	for _, v in ipairs(args) do
		a[#a + 1] = v
	end
	return run("sh", a)
end

local function basename(p) return p:match("[^/]+$") or p end
local function dirname(p) return p:match("^(.*)/[^/]*$") or "." end
local function stem_ext(name)
	local s, e = name:match("^(.+)%.([^.]+)$")
	if s then return s, e end
	return name, ""
end

-- Unique sibling path: dir/stem.ext, dir/stem (1).ext, ...
local function unique(dir, stem, ext)
	local suffix = ext ~= "" and ("." .. ext) or ""
	local candidate = dir .. "/" .. stem .. suffix
	local i = 1
	while fs.cha(Url(candidate)) do
		candidate = string.format("%s/%s (%d)%s", dir, stem, i, suffix)
		i = i + 1
	end
	return candidate
end

local A = {}

function A.quicklook(ctx)
	if #ctx.files == 0 then return notify("Nothing to preview", "warn") end
	detach("qlmanage", { "-p", table.unpack(ctx.files) })
end

function A.reveal(ctx)
	if #ctx.files == 0 then return notify("Nothing to reveal", "warn") end
	run("open", { "-R", table.unpack(ctx.files) })
end

function A.openwith(ctx)
	if #ctx.files == 0 then return notify("Nothing to open", "warn") end
	local app, ev = ya.input { title = "Open with app:", pos = { "top-center", y = 3, w = 50 } }
	if ev ~= 1 or not app or app == "" then return end
	local ok, err = run("open", { "-a", app, table.unpack(ctx.files) })
	if not ok then notify(err, "error") end
end

-- Split text typed/pasted by the terminal into file paths. Rex (like most terminals) types
-- dropped files as shell-escaped paths, so handle backslash escapes, quotes, file:// URLs.
local function shell_split(text)
	local out, cur, has, quote, i, n = {}, {}, false, nil, 1, #text
	local function push()
		if has then out[#out + 1] = table.concat(cur); cur, has = {}, false end
	end
	while i <= n do
		local c = text:sub(i, i)
		if quote then
			if c == quote then quote = nil
			elseif c == "\\" and quote == '"' and i < n then i = i + 1; cur[#cur + 1] = text:sub(i, i)
			else cur[#cur + 1] = c end
		elseif c == "\\" and i < n then i = i + 1; cur[#cur + 1] = text:sub(i, i); has = true
		elseif c == "'" or c == '"' then quote = c; has = true
		elseif c:match("%s") then push()
		else cur[#cur + 1] = c; has = true end
		i = i + 1
	end
	push()
	return out
end

local function normalize_path(p)
	if p:match("^file://") then
		p = p:gsub("^file://[^/]*", ""):gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
	end
	if p:sub(1, 2) == "~/" then p = HOME .. p:sub(2) end
	return p
end

local function all_exist(list)
	if #list == 0 then return false end
	for _, p in ipairs(list) do
		if p:sub(1, 1) ~= "/" or not fs.cha(Url(p)) then return false end
	end
	return true
end

local function parse_dropped(text)
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	local candidates = {}
	local a = {}
	for _, p in ipairs(shell_split(text)) do a[#a + 1] = normalize_path(p) end
	candidates[#candidates + 1] = a
	local b = {}
	for line in text:gmatch("[^\r\n]+") do b[#b + 1] = normalize_path(line:gsub("^%s+", ""):gsub("%s+$", "")) end
	candidates[#candidates + 1] = b
	candidates[#candidates + 1] = { normalize_path(text) } -- unescaped path containing spaces
	for _, c in ipairs(candidates) do
		if all_exist(c) then return c end
	end
	return nil
end

-- Receive files dropped on (or images pasted into) the Rex window: Rex types their paths
-- into this prompt; we copy them into the current folder.
function A.receive(ctx)
	local value, ev = ya.input {
		title = "Drop files onto Rex, or paste an image, then Enter",
		pos = { "center", w = 90 },
	}
	if ev ~= 1 or not value or value:match("^%s*$") then return end
	local paths = parse_dropped(value)
	if not paths then return notify("No existing file paths found in:\n" .. value:sub(1, 200), "warn") end

	local first, n, failed = nil, 0, {}
	for _, src in ipairs(paths) do
		local name = basename(src)
		local stem, ext = stem_ext(name)
		if name:match("^rex%-clipboard%-[%x%-]+%.%w+$") then
			stem = "pasted-" .. os.date("%Y%m%d-%H%M%S") -- Rex's temp name for pasted images
		end
		local dest = unique(ctx.cwd, stem, ext)
		local ok, err = run("cp", { "-R", "--", src, dest })
		if ok then
			n = n + 1
			first = first or dest
		else
			failed[#failed + 1] = name .. ": " .. tostring(err)
		end
	end
	if #failed > 0 then notify(table.concat(failed, "\n"), "error") end
	if first then
		ya.emit("reveal", { first })
		notify("Received " .. n .. " item(s)")
	end
end

function A.share(ctx)
	if #ctx.files == 0 then return notify("Nothing to share", "warn") end
	if not have_helper() then return end
	detach(DND, { "share", table.unpack(ctx.files) })
end

function A.airdrop(ctx)
	if #ctx.files == 0 then return notify("Nothing to send", "warn") end
	if not have_helper() then return end
	detach(DND, { "airdrop", table.unpack(ctx.files) })
end

-- Jump to the most recently modified file in ~/Downloads.
function A.newest()
	local dir = HOME .. "/Downloads"
	local entries, err = fs.read_dir(Url(dir), {})
	if not entries then return notify("Cannot read Downloads: " .. tostring(err), "error") end
	local best, best_t
	for _, e in ipairs(entries) do
		local n = e.name
		local partial = n:match("%.crdownload$") or n:match("%.download$") or n:match("%.part$")
		if not n:match("^%.") and not partial and not e.cha.is_dir then
			-- read_dir() reports mtime 0, so stat each entry
			local c = fs.cha(e.url)
			local t = c and c.mtime or 0
			if not best_t or t > best_t then best, best_t = e, t end
		end
	end
	if not best then return notify("Downloads is empty", "warn") end
	ya.emit("reveal", { best.url })
end

-- Image conversions via ImageMagick / sips / exiftool; output next to the source.
local IMAGE_ACTIONS = {
	{ on = "j", desc = "-> JPG (q90)", ext = "jpg" },
	{ on = "p", desc = "-> PNG", ext = "png" },
	{ on = "w", desc = "-> WebP (q85)", ext = "webp" },
	{ on = "r", desc = "Resize max 1600px", suffix = "-1600" },
	{ on = "h", desc = "Resize 50%", suffix = "-50" },
	{ on = "s", desc = "Strip metadata (EXIF/GPS)", suffix = "-clean", strip = true },
}

function A.image(ctx)
	if #ctx.files == 0 then return notify("No image selected", "warn") end
	local cands = {}
	for _, a in ipairs(IMAGE_ACTIONS) do
		cands[#cands + 1] = { on = a.on, desc = a.desc }
	end
	local idx = ya.which { cands = cands }
	if not idx then return end
	local act = IMAGE_ACTIONS[idx]

	local done, failed = 0, {}
	for _, f in ipairs(ctx.files) do
		local dir, name = dirname(f), basename(f)
		local stem, ext = stem_ext(name)
		local lext = ext:lower()
		local out_ext = act.ext or ext
		local out = unique(dir, stem .. (act.suffix or ""), out_ext)
		local ok, err
		if act.strip then
			-- exiftool refuses to overwrite, -o writes a clean copy.
			ok, err = run("exiftool", { "-all=", "-o", out, f })
		elseif act.ext == "jpg" and (lext == "heic" or lext == "heif") then
			ok, err = run("sips", { "-s", "format", "jpeg", "-s", "formatOptions", "90", f, "--out", out })
		else
			local args = { f }
			if act.suffix == "-1600" then
				args[#args + 1] = "-resize"
				args[#args + 1] = "1600x1600>"
			elseif act.suffix == "-50" then
				args[#args + 1] = "-resize"
				args[#args + 1] = "50%"
			elseif act.ext == "jpg" then
				args[#args + 1] = "-background"
				args[#args + 1] = "white"
				args[#args + 1] = "-flatten"
				args[#args + 1] = "-quality"
				args[#args + 1] = "90"
			elseif act.ext == "webp" then
				args[#args + 1] = "-quality"
				args[#args + 1] = "85"
			end
			args[#args + 1] = out
			ok, err = run("magick", args)
		end
		if ok then done = done + 1 else failed[#failed + 1] = name .. ": " .. tostring(err) end
	end
	if #failed > 0 then notify(table.concat(failed, "\n"), "error") end
	if done > 0 then notify(act.desc .. ": " .. done .. " file(s)") end
end

-- Rex panes. Rex sets REX_BLOCK (the ID of this terminal's block, which also names its
-- session) and REX_SERVER in every terminal it opens, so a plain `rex split` splits the pane
-- yazi runs in. REX_BIN_DIR, when set, holds the rex CLI even if it is not on PATH.
local function in_rex() return (os.getenv("REX_BLOCK") or "") ~= "" end

local function rex_bin()
	local dir = os.getenv("REX_BIN_DIR")
	if dir and dir ~= "" and fs.cha(Url(dir .. "/rex")) then return dir .. "/rex" end
	return "rex"
end

local function rex_split(dir, direction, ratio, cmd)
	local args = { "split", "--split=" .. direction, "--ratio", tostring(ratio), "-c", dir }
	if cmd then
		args[#args + 1] = "--"
		for _, v in ipairs(cmd) do args[#args + 1] = v end
	end
	local ok, err = run(rex_bin(), args)
	if not ok then notify("rex split failed: " .. tostring(err), "error") end
end

local NOT_REX = "This key opens a pane next to yazi and needs the Rex terminal."

-- e t: a terminal in this folder. In Rex a pane below; in Terminal or iTerm a new window.
function A.term(ctx)
	if in_rex() then return rex_split(ctx.cwd, "below", 35) end
	local app = ({ Apple_Terminal = "Terminal", ["iTerm.app"] = "iTerm" })[os.getenv("TERM_PROGRAM") or ""]
	if not app then return notify(NOT_REX, "warn") end
	local ok, err = run("open", { "-a", app, ctx.cwd })
	if not ok then notify(tostring(err), "error") end
end

function A.lazygit(ctx)
	if not in_rex() then return notify(NOT_REX, "warn") end
	rex_split(ctx.cwd, "below", 70, { "lazygit" })
end

function A.nvim(ctx)
	if not in_rex() then return notify(NOT_REX, "warn") end
	rex_split(ctx.cwd, "right", 55, { "nvim", ctx.hovered or ctx.cwd })
end

local M = {}

function M:entry(job)
	local action = job.args[1]
	local fn = action and A[action]
	if not fn then return notify("Unknown action: " .. tostring(action), "error") end
	local ok, e = pcall(fn, get_ctx())
	if not ok then
		ya.err("tools", tostring(e))
		notify(tostring(e), "error")
	end
end

return M

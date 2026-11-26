--- @since 25.12.29
-- Drag & drop bridge (macOS) using the yazi-dnd helper (~/.local/bin/yazi-dnd).
--   plugin dnd -- drag   : panel under the mouse; drag selected/hovered files out
--   plugin dnd -- drop   : drop zone; files/images dropped in land in the cwd

local selected_or_hovered = ya.sync(function()
	local paths = {}
	for _, f in pairs(cx.active.selected) do
		-- items are File objects (tostring() gives "File: 0x..."), take their url
		paths[#paths + 1] = tostring(f.url or f)
	end
	local from_selection = #paths > 0
	if #paths == 0 and cx.active.current.hovered then
		paths[1] = tostring(cx.active.current.hovered.url)
	end
	return paths, from_selection
end)

local cwd = ya.sync(function() return tostring(cx.active.current.cwd) end)

local BIN = os.getenv("YAZI_DND") or (os.getenv("HOME") .. "/.local/bin/yazi-dnd")

local function fail(msg) ya.notify { title = "DnD", content = msg, timeout = 5, level = "error" } end

local function run(job)
		local action = job.args[1]
		if not fs.cha(Url(BIN)) then
			return fail("Helper not found at " .. BIN .. ". Run install.sh from the bye-bye-finder folder.")
		end
		if action == "drag" then
			local paths, from_selection = selected_or_hovered()
			if #paths == 0 then return fail("Nothing to drag") end
			-- Detach: a child spawned by the plugin is killed when the plugin task ends.
			local out, err = Command("sh")
				:arg({ "-c", 'nohup "$0" drag "$@" >/dev/null 2>&1 &', BIN })
				:arg(paths)
				:output()
			if not out then return fail("yazi-dnd: " .. tostring(err)) end
			-- like yank/paste, a drag consumes the selection, so stale selections cannot pile up
			if from_selection then ya.emit("escape", { select = true }) end
		elseif action == "drop" then
			local out, err = Command(BIN):arg({ "drop", cwd() }):stdout(Command.PIPED):output()
			if not out then return fail("yazi-dnd: " .. tostring(err)) end
			local first = out.stdout:match("[^\n]+")
			if first then
				ya.emit("reveal", { first })
				local n = select(2, out.stdout:gsub("\n", ""))
				ya.notify { title = "DnD", content = "Received " .. n .. " item(s)", timeout = 3 }
			end
		else
			fail("usage: plugin dnd -- drag|drop")
		end
end

local M = {}

function M:entry(job)
	local ok, e = pcall(run, job)
	if not ok then
		ya.err("dnd", tostring(e))
		fail(tostring(e))
	end
end

return M

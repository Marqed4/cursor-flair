-- rainbow-road.nvim: the text you just typed becomes a rainbow road.
--
-- require("rainbow_road").setup({})
--
-- Every option is described in lua/rainbow_road/config.lua.

local config = require("rainbow_road.config")
local road = require("rainbow_road.road")

local M = {}

local namespace = vim.api.nvim_create_namespace("rainbow_road")
local options ---@type table
local timer = nil
local enabled = false

local function now_seconds()
	return vim.uv.hrtime() / 1e9
end

local function stop_timer()
	if timer then
		timer:stop()
		timer:close()
		timer = nil
	end
end

local function tick(now)
	road.update(now or now_seconds(), options)
	if road.count() == 0 then stop_timer() end
end

local function start_timer()
	if timer then return end
	timer = vim.uv.new_timer()
	timer:start(
		options.tick_ms,
		options.tick_ms,
		vim.schedule_wrap(function()
			if enabled and timer then tick() end
		end)
	)
end

-- The character that was just typed sits before the cursor
local function add_last_character(now)
	local row, column = unpack(vim.api.nvim_win_get_cursor(0))
	if column == 0 then return end
	local before = vim.api.nvim_get_current_line():sub(1, column)
	local from = vim.fn.byteidx(before, vim.fn.strchars(before) - 1)
	if from < 0 or not before:sub(from + 1):match("%S") then return end
	road.add(0, row - 1, from, column, now, options)
end

--- Put the character before the cursor on the road. `now` (seconds) is for tests.
function M.add_keystroke(now)
	if not enabled then return end
	now = now or now_seconds()
	if vim.api.nvim_get_mode().mode:sub(1, 1) == "i" then add_last_character(now) end
	start_timer()
end

--- Move the road along to the time `now` (seconds). The timer does this on its own.
M.tick = tick

-- `typed` is the key as pressed, before mappings, so auto-inserted pairs count once
local function on_key(_, typed)
	if not typed or typed == "" then return end
	if vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" then return end
	if vim.tbl_contains(options.filetypes_disabled, vim.bo.filetype) then return end

	-- One character, not a special key or a control key other than Tab and Enter
	local first = typed:byte(1)
	if first == 0x80 or first == 127 then return end
	if first < 32 and typed ~= "\t" and typed ~= "\r" then return end
	if vim.fn.strchars(typed, true) ~= 1 then return end

	vim.schedule(function()
		M.add_keystroke()
	end)
end

function M.enable()
	if enabled or not options then return end
	enabled = true
	road.refresh()
	vim.on_key(on_key, namespace)
	vim.api.nvim_create_autocmd("ColorScheme", {
		group = vim.api.nvim_create_augroup("RainbowRoad", { clear = true }),
		callback = road.refresh,
	})
end

--- Stop, and give back the text colors.
function M.disable()
	if not enabled then return end
	enabled = false
	vim.on_key(nil, namespace)
	pcall(vim.api.nvim_del_augroup_by_name, "RainbowRoad")
	stop_timer()
	road.clear()
end

function M.toggle()
	if enabled then
		M.disable()
	else
		M.enable()
	end
end

--- Current state, for tuning your options.
function M.status()
	if not options then return nil end
	return { enabled = enabled, length = road.count() }
end

function M.setup(opts)
	local resolved = config.resolve(opts)
	M.disable()
	options = resolved

	vim.api.nvim_create_user_command("RainbowRoadToggle", M.toggle, {})
	vim.api.nvim_create_user_command("RainbowRoad", function()
		local status = M.status()
		vim.notify(("rainbow-road %s: %d characters on the road"):format(status.enabled and "on" or "off", status.length))
	end, {})

	if options.enabled then M.enable() end
end

return M

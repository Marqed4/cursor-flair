-- Run from the repository root:
--   nvim --headless --clean -l tests/run.lua
-- smear-cursor.nvim is found in lazy.nvim's folder, or set SMEAR_CURSOR_PATH.

local root = vim.fn.getcwd()
local smear_path = vim.env.SMEAR_CURSOR_PATH
if not smear_path then
	-- --clean changes nothing about where data lives, so this finds lazy's copy
	smear_path = vim.fn.stdpath("data") .. "/lazy/smear-cursor.nvim"
end
vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:prepend(smear_path)

local config = require("cursor_flair.config")
local heat = require("cursor_flair.heat")

local failures, total = 0, 0
local function test(name, body)
	total = total + 1
	local ok, message = pcall(body)
	if not ok then failures = failures + 1 end
	io.stdout:write((ok and "ok   " or "FAIL ") .. name .. (ok and "" or ("\n     " .. tostring(message))) .. "\n")
end

local function equal(actual, expected, what)
	if actual ~= expected then
		error((what or "value") .. ": expected " .. vim.inspect(expected) .. ", got " .. vim.inspect(actual), 2)
	end
end

local function raises(body, text)
	local ok, message = pcall(body)
	equal(ok, false, "raised")
	assert(tostring(message):find(text, 1, true), "message was: " .. tostring(message))
end

-- Heat after typing steadily at `speed` WPM for `seconds`
local function typed(speed, seconds, wpm, half_life, cap)
	local value, step = 0, 1 / heat.chars_per_second(speed)
	for _ = 1, math.floor(seconds / step) do
		value = math.min(cap or 1, heat.decay(value, step, half_life) + heat.gain(wpm, half_life))
	end
	return value
end

test("slow and fast typists reach the same stages at their own speed", function()
	local stages = config.resolve({}).stages
	for _, wpm in ipairs({ 30, 80, 140 }) do
		equal(heat.stage_index(typed(wpm, 6, wpm, 1.5), stages), 4, "full speed at " .. wpm)
		equal(heat.stage_index(typed(wpm * 0.5, 10, wpm, 1.5), stages), 2, "half speed at " .. wpm)
		equal(heat.stage_index(typed(wpm * 0.2, 10, wpm, 1.5), stages), 1, "slow at " .. wpm)
	end
end)

test("sparks stay off below spark_wpm and turn on at it", function()
	local function sparks(speed)
		return heat.spark_rate(typed(speed, 6, 80, 1.5), 80, 60, { 60, 300 })
	end
	equal(sparks(45), nil, "below")
	assert(sparks(60), "expected sparks at the threshold speed")
	assert(sparks(80) > sparks(60), "expected more sparks when faster")
end)

test("spark_wpm above wpm is still reachable", function()
	local cap = heat.cap(50, 80)
	assert(heat.spark_rate(typed(80, 6, 50, 1.5, cap), 50, 80, { 60, 300 }), "expected sparks")
	equal(heat.spark_rate(typed(50, 6, 50, 1.5, cap), 50, 80, { 60, 300 }), nil, "at wpm")
end)

test("spark_wpm = false turns sparks off", function()
	equal(config.resolve({ spark_wpm = false }).spark_wpm, false)
	equal(heat.spark_rate(1, 80, false, { 60, 300 }), nil)
end)

test("defaults and overrides", function()
	equal(config.resolve({ wpm = 80 }).spark_wpm, 52, "spark_wpm")
	local result = config.resolve({ stages = { { at = 0.5, color = "#000000" }, { at = 0 } } })
	equal(#result.stages, 2, "stages are replaced, not merged")
	equal(result.stages[1].at, 0, "stages are sorted")
	equal(config.resolve({ sparks = { gravity = 5 } }).sparks.lifetime, 900, "other spark options kept")
	equal(config.resolve({}).sparks.chunky, false)
end)

test("bad options are rejected", function()
	raises(function()
		config.resolve({ wpm = -1 })
	end, "`wpm`")
	raises(function()
		config.resolve({ wmp = 80 })
	end, "unknown option `wmp`")
	raises(function()
		config.resolve({ stages = { { at = 0, color = "#12" } } })
	end, "color")
end)

local smear = require("smear_cursor")
smear.setup({ cursor_color = "#CC338B" })
local flair = require("cursor_flair")

local function burst(count, gap, start)
	for i = 0, count - 1 do
		flair.add_keystroke(start + i * gap)
	end
	return start + (count - 1) * gap
end

test("typing changes smear-cursor, cooling restores it", function()
	flair.setup({ wpm = 80 })
	local before = { smear.cursor_color, smear.max_length_insert_mode, smear.particles_enabled, smear.particle_max_num }

	local last = burst(60, 0.15, 100)
	equal(flair.status().stage, 4, "stage")
	equal(smear.cursor_color, "#FFF4D6", "color")
	equal(smear.max_length_insert_mode, 10, "trail")
	equal(smear.particles_enabled, true, "particles")
	equal(smear.min_distance_emit_particles, 0, "spark distance")

	flair.tick(last + 60)
	equal(flair.status().heat, 0, "heat")
	equal(smear.cursor_color, before[1], "color restored")
	equal(smear.max_length_insert_mode, before[2], "trail restored")
	equal(smear.particles_enabled, before[3], "particles restored")
	equal(smear.particle_max_num, before[4], "particle limit restored")
end)

test("warm without sparks emits nothing", function()
	flair.setup({ wpm = 80, spark_wpm = 200 })
	burst(12, 0.15, 200)
	equal(smear.particle_max_num, 0)
	flair.disable()
end)

test("disable restores settings, and a custom smear option applies", function()
	flair.setup({ wpm = 80, stages = { { at = 0, smear = { damping_insert_mode = 0.6 } } } })
	local original = require("smear_cursor.config").damping_insert_mode
	burst(3, 0.15, 300)
	equal(smear.damping_insert_mode, 0.6)
	flair.disable()
	equal(smear.damping_insert_mode, original)
end)

test("spark options reach smear-cursor and amount scales them", function()
	flair.setup({ wpm = 80, sparks = { amount = 2, speed = 33, chunky = true } })
	burst(60, 0.15, 350)
	equal(smear.particle_max_num, 1200, "count")
	equal(smear.legacy_computing_symbols_support, true, "chunky")
	equal(smear.particles_per_second, 2800, "rate")
	equal(smear.particle_max_initial_velocity, 33, "speed")
	flair.disable()
	equal(smear.particle_max_initial_velocity, require("smear_cursor.config").particle_max_initial_velocity)
	raises(function()
		config.resolve({ sparks = { amount = -1 } })
	end, "sparks.amount")
end)

test("unknown smear option is rejected", function()
	raises(function()
		flair.setup({ stages = { { at = 0, smear = { nope = 1 } } } })
	end, "`nope`")
end)

test("tint_cursor adds to guicursor and removes itself", function()
	flair.setup({ wpm = 80, tint_cursor = true })
	local original = vim.o.guicursor
	burst(60, 0.15, 400)
	assert(vim.startswith(vim.o.guicursor, "a:CursorFlair"), vim.o.guicursor)
	flair.disable()
	equal(vim.o.guicursor, original)
end)

test("real keystrokes in insert mode add heat", function()
	local child = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "--clean" }, { rpc = true })
	vim.rpcrequest(child, "nvim_exec_lua", [[
		local root, smear_path = ...
		vim.opt.runtimepath:prepend(root)
		vim.opt.runtimepath:prepend(smear_path)
		require("smear_cursor").setup({})
		require("cursor_flair").setup({ wpm = 80, half_life = 1000 })
	]], { root, smear_path })
	local function heat_value()
		vim.wait(100)
		return vim.rpcrequest(child, "nvim_exec_lua", "return require('cursor_flair').status().heat", {})
	end

	vim.rpcrequest(child, "nvim_input", "jjkk")
	equal(heat_value(), 0, "normal mode")
	vim.rpcrequest(child, "nvim_input", "ihello")
	local after = heat_value()
	local expected = 5 * heat.gain(80, 1000)
	assert(math.abs(after - expected) < expected * 0.05, "five characters, got " .. after .. " of " .. expected)
	vim.rpcrequest(child, "nvim_input", "<Left><BS><Esc>")
	assert(heat_value() <= after, "special keys must not add heat")
	vim.fn.jobstop(child)
end)

io.stdout:write(("\n%d of %d passed\n"):format(total - failures, total))
os.exit(failures == 0 and 0 or 1)

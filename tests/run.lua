-- Run from the repository root:
--   nvim --headless --clean -l tests/run.lua

local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)

local color = require("rainbow_road.color")
local config = require("rainbow_road.config")
local road = require("rainbow_road.road")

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

local options = config.resolve({})

test("hsv gives the primary colors and wraps around", function()
	equal(color.hsv(0, 1, 1), "#FF0000")
	equal(color.hsv(120, 1, 1), "#00FF00")
	equal(color.hsv(240, 1, 1), "#0000FF")
	equal(color.hsv(360, 1, 1), "#FF0000")
	equal(color.hsv(-120, 1, 1), "#0000FF")
	equal(color.hsv(60, 0, 1), "#FFFFFF")
	equal(color.mix("#000000", "#FFFFFF", 0.5), "#808080")
end)

test("neighbours differ by the spread and the rainbow slides with time", function()
	equal(road.hue(3, 0, options) - road.hue(2, 0, options), options.spread)
	equal(road.hue(1, 1, options), (options.spread + options.flow) % 360)
	assert(road.hue(7, 123.4, options) < 360)
end)

test("strength drops with age and with rank", function()
	equal(road.strength(0, 0, options), 1)
	assert(road.strength(1, 0, options) < road.strength(0.5, 0, options))
	assert(road.strength(0, 5, options) < road.strength(0, 2, options))
	equal(road.strength(0, options.length, options), 0)
	equal(road.strength(options.lifetime / 1000, 0, options), 0)
end)

test("defaults work and bad options are named", function()
	config.resolve()
	config.resolve({ length = 10, lane = false })
	raises(function() config.resolve({ colour = 1 }) end, "unknown option `colour`")
	raises(function() config.resolve({ length = 0 }) end, "`length`")
	raises(function() config.resolve({ length = 2.5 }) end, "whole number")
	raises(function() config.resolve({ saturation = 2 }) end, "`saturation`")
	raises(function() config.resolve({ lane = "wavy" }) end, "`lane`")
	raises(function() config.resolve({ enabled = "yes" }) end, "`enabled`")
end)

local function fresh_buffer(lines)
	local buffer = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
	return buffer
end

local function marks_in(buffer)
	local namespace = vim.api.nvim_create_namespace("rainbow_road_marks")
	return vim.api.nvim_buf_get_extmarks(buffer, namespace, 0, -1, { details = true })
end

test("characters join the road, change color, and leave when faded", function()
	road.clear()
	local buffer = fresh_buffer({ "abc" })
	for column = 0, 2 do
		road.add(buffer, 0, column, column + 1, 0, options)
	end
	equal(road.count(), 3, "on the road")
	local first = marks_in(buffer)[1][4].hl_group
	road.update(0.5, options)
	local later = marks_in(buffer)[1][4].hl_group
	assert(first ~= later, "color did not change: " .. first)
	road.update(options.lifetime / 1000 + 0.1, options)
	equal(road.count(), 0, "after the lifetime")
	equal(#marks_in(buffer), 0, "extmarks left")
end)

test("the newest characters get a lane and bold, older ones do not", function()
	road.clear()
	local text = string.rep("x", 12)
	local buffer = fresh_buffer({ text })
	for column = 0, 11 do
		road.add(buffer, 0, column, column + 1, 0, options)
	end
	road.update(0, options)
	local newest = marks_in(buffer)
	table.sort(newest, function(a, b) return a[3] < b[3] end)
	local head = vim.api.nvim_get_hl(0, { name = newest[12][4].hl_group, link = false })
	local tail = vim.api.nvim_get_hl(0, { name = newest[1][4].hl_group, link = false })
	assert(head.bold and head.undercurl and head.sp, "head should be bold with a lane: " .. vim.inspect(head))
	assert(not tail.bold and not tail.undercurl, "tail should be plain: " .. vim.inspect(tail))
end)

test("the road is no longer than its length", function()
	road.clear()
	local short = config.resolve({ length = 5 })
	local buffer = fresh_buffer({ string.rep("y", 20) })
	for column = 0, 19 do
		road.add(buffer, 0, column, column + 1, 0, short)
		road.update(0, short)
	end
	assert(road.count() <= 5, "count was " .. road.count())
end)

test("the lane can be turned off", function()
	road.clear()
	local plain = config.resolve({ lane = false })
	local buffer = fresh_buffer({ "z" })
	road.add(buffer, 0, 0, 1, 0, plain)
	local hl = vim.api.nvim_get_hl(0, { name = marks_in(buffer)[1][4].hl_group, link = false })
	assert(not hl.undercurl and not hl.underline and not hl.sp, vim.inspect(hl))
end)

test("deleted text leaves the road without an error", function()
	road.clear()
	local buffer = fresh_buffer({ "hello" })
	road.add(buffer, 0, 4, 5, 0, options)
	vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { "" })
	road.update(0.3, options)
	equal(road.count(), 0)
end)

test("a new colorscheme makes the groups again", function()
	road.clear()
	local buffer = fresh_buffer({ "q" })
	road.add(buffer, 0, 0, 1, 0, options)
	local name = marks_in(buffer)[1][4].hl_group
	vim.cmd("highlight clear")
	road.refresh()
	road.update(0, options)
	local hl = vim.api.nvim_get_hl(0, { name = marks_in(buffer)[1][4].hl_group, link = false })
	assert(hl.fg, "group has no color after refresh: " .. name)
end)

-- A real editor in a child process, typing through the keyboard path
local function start_child(setup)
	local child = vim.fn.jobstart({ vim.v.progpath, "--embed", "--headless", "--clean" }, { rpc = true })
	local function lua(code, ...)
		return vim.rpcrequest(child, "nvim_exec_lua", code, { ... })
	end
	lua("vim.opt.runtimepath:prepend((...)); require('rainbow_road').setup(" .. setup .. ")", root)
	return child, lua
end

test("typing in a real editor puts the text on the road and leaves it unchanged", function()
	local child, lua = start_child("{ lifetime = 400 }")
	vim.rpcrequest(child, "nvim_input", "ihello road")
	assert(vim.wait(1000, function()
		return lua("return require('rainbow_road.road').count()") >= 8
	end, 20), "expected characters on the road")
	equal(vim.rpcrequest(child, "nvim_get_current_line"), "hello road", "text")
	assert(vim.wait(3000, function()
		return lua("return require('rainbow_road.road').count()") == 0
	end, 50), "expected the road to empty")
	vim.rpcrequest(child, "nvim_input", "<Esc>")
	equal(lua("return vim.v.errmsg"), "", "no errors")
	vim.fn.jobstop(child)
end)

test("filetypes can be turned off", function()
	local child, lua = start_child("{ filetypes_disabled = { 'markdown' } }")
	vim.rpcrequest(child, "nvim_command", "set filetype=markdown")
	vim.rpcrequest(child, "nvim_input", "ihello")
	vim.wait(300)
	equal(lua("return require('rainbow_road.road').count()"), 0)
	vim.fn.jobstop(child)
end)

io.stdout:write(("\n%d of %d passed\n"):format(total - failures, total))
vim.cmd(failures == 0 and "qa!" or "cquit 1")

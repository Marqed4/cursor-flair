-- The road: the characters you typed most recently, in rainbow colors.
--
-- Every character gets a number as it is typed. Its hue comes from that number,
-- so neighbours differ by `spread` degrees, plus a part that slides with time
-- so the rainbow flows along the road. A character is strongest when new and
-- fades back to your text color, either as it ages or as newer characters push
-- it toward the end of the road, whichever comes first.
--
-- Each character has an extmark. Its highlight is picked from a small set of
-- groups (hue step, strength step, lane, bold) that are made when first needed.

local color = require("rainbow_road.color")

local M = {}

local HUES = 24 -- hue is rounded to one of these steps
local LEVELS = 5 -- strength is rounded to one of these steps
local PRIORITY = 200

local namespace = vim.api.nvim_create_namespace("rainbow_road_marks")
local marks = {} -- oldest first: { buffer, id, number, born, key }
local counter = 0
local defined = {}
local text_color = "#C0C0C0"

--- Hue in degrees for the character with this number, at time `now` (seconds).
function M.hue(number, now, options)
	return (number * options.spread + now * options.flow) % 360
end

--- Strength from 0 to 1 for a character of this age (seconds) and rank
--- (0 is the newest on the road).
function M.strength(age, rank, options)
	local by_time = 1 - age / (options.lifetime / 1000)
	local by_rank = 1 - rank / options.length
	return math.max(0, math.min(1, by_time, by_rank))
end

local function group_name(key)
	return ("RainbowRoad%d_%d_%d%d"):format(key.hue, key.level, key.lane and 1 or 0, key.bold and 1 or 0)
end

local function define(key, options)
	local name = group_name(key)
	if defined[name] then return name end
	defined[name] = true
	local hue = (key.hue - 1) * (360 / HUES)
	local level = key.level / LEVELS
	local rainbow = color.hsv(hue, options.saturation, options.brightness)
	local spec = { fg = color.mix(text_color, rainbow, level), bold = key.bold or nil }
	if key.lane then
		spec.sp = color.mix(text_color, color.hsv(hue + 180, options.saturation, options.brightness), level)
		spec[options.lane] = true
	end
	vim.api.nvim_set_hl(0, name, spec)
	return name
end

--- Forget the highlight groups so they are made again, for a new colorscheme.
function M.refresh()
	local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
	text_color = normal.fg and color.from_number(normal.fg) or "#C0C0C0"
	defined = {}
	for _, mark in ipairs(marks) do
		mark.key = false -- set again, so the new groups are used
	end
end

local function pick_key(number, now, born, rank, options)
	local strength = M.strength(now - born, rank, options)
	local level = math.floor(strength * LEVELS + 0.5)
	if level < 1 then return nil end
	local step = math.floor(M.hue(number, now, options) / (360 / HUES) + 0.5) % HUES + 1
	return {
		hue = step,
		level = level,
		lane = options.lane ~= false and rank < options.lane_length,
		bold = rank < options.bold_length,
	}
end

local function same(a, b)
	return b and a.hue == b.hue and a.level == b.level and a.lane == b.lane and a.bold == b.bold
end

local function mark_options(key, options, extra)
	return vim.tbl_extend("force", {
		hl_group = define(key, options),
		priority = PRIORITY,
		invalidate = true,
		undo_restore = false,
		strict = false,
	}, extra or {})
end

function M.remove(index)
	local mark = table.remove(marks, index)
	if mark and vim.api.nvim_buf_is_valid(mark.buffer) then pcall(vim.api.nvim_buf_del_extmark, mark.buffer, namespace, mark.id) end
end

--- Put the characters from byte `from` to `to` on `row` (0-based) at the head of the road.
function M.add(buffer, row, from, to, now, options)
	counter = counter + 1
	local key = pick_key(counter, now, now, 0, options)
	if not key then return end
	local ok, id = pcall(vim.api.nvim_buf_set_extmark, buffer, namespace, row, from, mark_options(key, options, { end_col = to }))
	if not ok then return end
	table.insert(marks, { buffer = buffer, id = id, number = counter, born = now, key = key })
end

--- Move every character along to the time `now` (seconds).
function M.update(now, options)
	for index = #marks, 1, -1 do
		local mark = marks[index]
		local rank = counter - mark.number
		local key = pick_key(mark.number, now, mark.born, rank, options)
		if not key or not vim.api.nvim_buf_is_valid(mark.buffer) then
			M.remove(index)
		elseif not same(key, mark.key) then
			local where = vim.api.nvim_buf_get_extmark_by_id(mark.buffer, namespace, mark.id, { details = true })
			if #where == 0 or where[3].invalid then
				M.remove(index)
			else
				vim.api.nvim_buf_set_extmark(
					mark.buffer,
					namespace,
					where[1],
					where[2],
					mark_options(key, options, { id = mark.id, end_row = where[3].end_row, end_col = where[3].end_col })
				)
				mark.key = key
			end
		end
	end
end

--- Number of characters on the road.
function M.count()
	return #marks
end

--- Take everyone off the road.
function M.clear()
	local seen = {}
	for _, mark in ipairs(marks) do
		if not seen[mark.buffer] and vim.api.nvim_buf_is_valid(mark.buffer) then
			seen[mark.buffer] = true
			vim.api.nvim_buf_clear_namespace(mark.buffer, namespace, 0, -1)
		end
	end
	marks = {}
end

M.refresh()

return M

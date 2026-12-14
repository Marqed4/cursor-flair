-- Default options and validation. Pass any of these to `setup()` to change them.

local M = {}

M.defaults = {
	enabled = true,

	-- Your typing speed in words per minute (WPM). Typing steadily at this
	-- speed takes the cursor to max heat.
	--
	-- To find yours, take a test at https://www.typingtest.com/ or any other
	-- typing test that uses the standard WPM formula:
	--   WPM = (characters typed / 5) / minutes
	--
	-- Code is usually slower to type than plain English. If you rarely reach
	-- max heat while coding, lower this number.
	wpm = 40,

	-- The speed, in WPM, at which you want sparks to start.
	-- Lower: sparks show up often. Higher: sparks are a reward for bursts.
	-- Sparks appear after about 4 seconds at this speed, sooner if faster.
	-- nil: 65% of `wpm`. false: no sparks.
	spark_wpm = nil,

	-- Seconds it takes to lose half of the heat. Higher cools more slowly.
	half_life = 1.5,

	-- The stage with the highest `at` that the heat has reached is used.
	-- `at` is a heat level: 1 is your `wpm`. Typing steadily at 40% of your
	-- `wpm` settles the heat near 0.4.
	--   color: "#rrggbb" or a highlight group name. nil keeps your smear color.
	--   trail: maximum smear length in insert mode. nil keeps your setting.
	--   smear: any smear-cursor option to change while in this stage.
	-- Your list replaces this one, so include every stage you want.
	stages = {
		{ at = 0 },
		{
			at = 0.40,
			color = "#FF8C00",
			trail = 3,
			smear = { trailing_stiffness_insert_mode = 0.35, distance_stop_animating_vertical_bar = 0.1 },
		},
		{
			at = 0.65,
			color = "#FFD000",
			trail = 6,
			smear = { trailing_stiffness_insert_mode = 0.25, distance_stop_animating_vertical_bar = 0.1 },
		},
		{
			at = 0.85,
			color = "#FFF4D6",
			trail = 10,
			smear = { trailing_stiffness_insert_mode = 0.15, distance_stop_animating_vertical_bar = 0.1 },
		},
	},

	sparks = {
		amount = 1, -- quick dial: 0.5 halves the sparks, 2 doubles them
		per_second = { 350, 1400 }, -- at `spark_wpm`, and at max heat
		per_cell = 6, -- extra sparks for each cell the cursor moves
		max_count = 600, -- most sparks on screen at once
		lifetime = 900, -- longest a spark lasts, in milliseconds
		fade = 0.8, -- 1: lifetimes spread evenly, higher: most sparks die early
		speed = 32, -- how fast sparks burst out, in cells per second
		jitter = 100, -- random wobble while flying
		gravity = -12, -- negative rises, positive falls
		spread = 1, -- 0: from one point, 1: from the whole cursor
		over_text = false, -- true draws sparks over characters
		-- true draws fresh sparks as solid blocks. Needs a terminal and font with
		-- legacy computing symbols. Leave off if you see empty boxes.
		chunky = false,
	},

	-- Also color the cursor while it rests. This edits 'guicursor', and whether
	-- the color updates live depends on your terminal.
	tint_cursor = false,

	filetypes_disabled = {},

	-- How often the heat is updated while it is above zero, in milliseconds.
	tick_ms = 50,
}

local function fail(message)
	error("cursor-flair: " .. message, 0)
end

local function positive(value)
	return type(value) == "number" and value > 0
end

local function check_keys(given, allowed, prefix)
	for key in pairs(given) do
		if allowed[key] == nil then fail("unknown option `" .. prefix .. tostring(key) .. "`") end
	end
end

--- Merge user options into the defaults and validate the result.
--- Lists (stages, per_second) replace the default list.
function M.resolve(opts)
	opts = opts or {}
	local known = vim.deepcopy(M.defaults)
	known.spark_wpm = true
	check_keys(opts, known, "")
	if type(opts.sparks) == "table" then check_keys(opts.sparks, M.defaults.sparks, "sparks.") end

	local result = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)

	if not positive(result.wpm) then fail("`wpm` must be a number above 0") end
	if result.spark_wpm == nil then result.spark_wpm = 0.65 * result.wpm end
	if result.spark_wpm ~= false and not positive(result.spark_wpm) then
		fail("`spark_wpm` must be a number above 0, false or nil")
	end
	if not positive(result.half_life) then fail("`half_life` must be a number above 0") end
	if not positive(result.tick_ms) or result.tick_ms % 1 ~= 0 then fail("`tick_ms` must be a whole number above 0") end

	local rate = result.sparks.per_second
	if type(rate) ~= "table" or type(rate[1]) ~= "number" or type(rate[2]) ~= "number" then
		fail("`sparks.per_second` must be two numbers, such as { 250, 900 }")
	end
	for _, key in ipairs({ "amount", "per_cell", "max_count", "lifetime", "fade", "speed", "jitter", "spread" }) do
		local number = result.sparks[key]
		if type(number) ~= "number" or number < 0 then fail("`sparks." .. key .. "` must be 0 or more") end
	end
	if type(result.sparks.gravity) ~= "number" then fail("`sparks.gravity` must be a number") end

	if type(result.stages) ~= "table" or #result.stages == 0 then fail("`stages` must be a list with at least one stage") end
	for index, stage in ipairs(result.stages) do
		local name = "stages[" .. index .. "]"
		check_keys(stage, { at = true, color = true, trail = true, smear = true }, name .. ".")
		if type(stage.at) ~= "number" or stage.at < 0 then fail("`" .. name .. ".at` must be 0 or more") end
		local color = stage.color
		if color ~= nil and (type(color) ~= "string" or (color:sub(1, 1) == "#" and not color:match("^#%x%x%x%x%x%x$"))) then
			fail("`" .. name .. ".color` must be \"#rrggbb\" or a highlight group name")
		end
		if stage.trail ~= nil and not positive(stage.trail) then fail("`" .. name .. ".trail` must be above 0") end
		if stage.smear ~= nil and type(stage.smear) ~= "table" then fail("`" .. name .. ".smear` must be a table") end
	end
	table.sort(result.stages, function(a, b)
		return a.at < b.at
	end)

	return result
end

return M

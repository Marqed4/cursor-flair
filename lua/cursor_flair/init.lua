-- cursor-flair: typing heat for smear-cursor.nvim.
--
-- require("cursor_flair").setup({
--   -- Your typing speed in words per minute. Take a test at
--   -- https://www.typingtest.com/ or any test using the standard formula:
--   --   WPM = (characters typed / 5) / minutes
--   wpm = 40,
-- })
--
-- Every option is described in lua/cursor_flair/config.lua.

local config = require("cursor_flair.config")
local heat = require("cursor_flair.heat")

local M = {}

local HL_GROUP = "CursorFlair"
local GUICURSOR_ENTRY = "a:" .. HL_GROUP
local namespace = vim.api.nvim_create_namespace("cursor_flair")

local options ---@type table
local smear ---@type table
local baseline = {} -- smear-cursor settings as they were before cursor-flair
local applied = {} -- settings currently differing from, or equal to, baseline
local value = 0
local last_time = nil
local timer = nil
local enabled = false
local tinted = nil

local function now_seconds()
	return vim.uv.hrtime() / 1e9
end

-- Every smear-cursor option that any stage or the sparks may change
local function managed_keys()
	local keys = {
		"cursor_color",
		"cursor_color_insert_mode",
		"max_length_insert_mode",
		"particles_enabled",
		"particle_max_num",
		"min_distance_emit_particles",
		"particles_per_second",
		"particle_max_lifetime",
		"particle_gravity",
		"particle_spread",
		"particles_over_text",
		"particles_per_length",
		"particle_lifetime_distribution_exponent",
		"particle_max_initial_velocity",
		"particle_random_velocity",
		"legacy_computing_symbols_support",
	}
	for _, stage in ipairs(options.stages) do
		for key in pairs(stage.smear or {}) do
			if not vim.tbl_contains(keys, key) then table.insert(keys, key) end
		end
	end
	return keys
end

local function validate_smear_keys()
	local smear_defaults = require("smear_cursor.config")
	local color_keys = require("smear_cursor.color").config_variables
	for _, stage in ipairs(options.stages) do
		for key in pairs(stage.smear or {}) do
			if smear_defaults[key] == nil and not vim.tbl_contains(color_keys, key) then
				error("cursor-flair: `" .. key .. "` is not a smear-cursor option that can be changed", 0)
			end
		end
	end
end

local function remove_tint()
	if not tinted then return end
	local entries = vim.split(vim.o.guicursor, ",", { plain = true })
	entries = vim.tbl_filter(function(entry)
		return entry ~= GUICURSOR_ENTRY
	end, entries)
	vim.o.guicursor = table.concat(entries, ",")
	tinted = nil
end

local function set_tint(color)
	if not color then return remove_tint() end
	if color == tinted then return end
	local background = color
	if color:sub(1, 1) ~= "#" then background = vim.api.nvim_get_hl(0, { name = color, link = false }).bg end
	if not background then return remove_tint() end

	local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
	vim.api.nvim_set_hl(0, HL_GROUP, { bg = background, fg = normal.bg })
	remove_tint()
	-- Goes first so that smear-cursor's own hiding entry, added last, still wins
	local rest = vim.o.guicursor
	vim.o.guicursor = rest == "" and GUICURSOR_ENTRY or (GUICURSOR_ENTRY .. "," .. rest)
	tinted = color
end

-- Work out the smear-cursor settings for a heat level
local function settings_for(level)
	local settings = vim.deepcopy(baseline)

	local stage = options.stages[heat.stage_index(level, options.stages)]
	if stage then
		for key, setting in pairs(stage.smear or {}) do
			settings[key] = setting
		end
		if stage.color then
			settings.cursor_color = stage.color
			settings.cursor_color_insert_mode = stage.color
		end
		if stage.trail then settings.max_length_insert_mode = stage.trail end
	end

	local rate = heat.spark_rate(level, options.wpm, options.spark_wpm, options.sparks.per_second)
	if rate then
		settings.particles_enabled = true
		local sparks = options.sparks
		settings.particle_max_num = math.floor(sparks.max_count * sparks.amount)
		settings.min_distance_emit_particles = 0 -- typing moves one cell at a time
		settings.particles_per_second = math.floor(rate * sparks.amount / 10 + 0.5) * 10
		settings.particles_per_length = sparks.per_cell * sparks.amount
		settings.particle_max_lifetime = sparks.lifetime
		settings.particle_lifetime_distribution_exponent = sparks.fade
		settings.particle_max_initial_velocity = sparks.speed
		settings.particle_random_velocity = sparks.jitter
		settings.particle_gravity = sparks.gravity
		settings.particle_spread = sparks.spread
		settings.particles_over_text = sparks.over_text
		if sparks.chunky then settings.legacy_computing_symbols_support = true end
	elseif options.spark_wpm and not baseline.particles_enabled and level > 0 then
		-- Keep smear-cursor tracking the cursor without emitting, so the first
		-- spark does not stretch back to wherever tracking last stopped
		settings.particles_enabled = true
		settings.particle_max_num = 0
	end

	return settings, stage
end

local function assign(settings)
	for _, key in ipairs(managed_keys()) do
		-- Only write changes: setting a color clears smear-cursor's highlight cache
		if settings[key] ~= applied[key] then
			smear[key] = settings[key]
			applied[key] = settings[key]
		end
	end
end

local function apply()
	local settings, stage = settings_for(value)
	assign(settings)
	if options.tint_cursor then set_tint(stage and stage.color) end
end

local function stop_timer()
	if timer then
		timer:stop()
		timer:close()
		timer = nil
	end
end

local function cool(now)
	if last_time then value = heat.decay(value, math.max(0, now - last_time), options.half_life) end
	last_time = now
end

local function tick(now)
	cool(now or now_seconds())
	-- Cold, without swallowing a keystroke that only just arrived
	if value < math.min(0.01, heat.gain(options.wpm, options.half_life) / 2) then
		value = 0
		last_time = nil
		stop_timer()
	end
	apply()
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

--- Count one typed character. `now` (seconds) is for tests.
function M.add_keystroke(now)
	if not enabled then return end
	cool(now or now_seconds())
	local gain = heat.gain(options.wpm, options.half_life)
	value = math.min(heat.cap(options.wpm, options.spark_wpm), value + gain)
	apply()
	start_timer()
end

--- Cool down to the time `now` (seconds). The timer does this on its own.
M.tick = tick

-- `typed` is the key as pressed, before mappings, so auto-inserted pairs count once
local function on_key(_, typed)
	if not typed or typed == "" then return end
	if vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" then return end

	-- One character, not a special key or a control key other than Tab and Enter
	local first = typed:byte(1)
	if first == 0x80 or first == 127 then return end
	if first < 32 and typed ~= "\t" and typed ~= "\r" then return end
	if vim.fn.strchars(typed, true) ~= 1 then return end
	if vim.tbl_contains(options.filetypes_disabled, vim.bo.filetype) then return end

	vim.schedule(function()
		M.add_keystroke()
	end)
end

function M.enable()
	if enabled or not options then return end
	baseline, applied = {}, {}
	for _, key in ipairs(managed_keys()) do
		baseline[key] = smear[key]
		applied[key] = smear[key]
	end
	enabled = true
	vim.on_key(on_key, namespace)
end

--- Stop, and put smear-cursor back the way it was.
function M.disable()
	if not enabled then return end
	enabled = false
	vim.on_key(nil, namespace)
	stop_timer()
	value, last_time = 0, nil
	assign(baseline)
	remove_tint()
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
	return {
		enabled = enabled,
		heat = value,
		speed = value * options.wpm,
		stage = heat.stage_index(value, options.stages),
		sparks = heat.spark_rate(value, options.wpm, options.spark_wpm, options.sparks.per_second) ~= nil,
	}
end

function M.setup(opts)
	local resolved = config.resolve(opts)

	local found, module = pcall(require, "smear_cursor")
	if not found then error("cursor-flair: smear-cursor.nvim is required, install it first", 0) end

	M.disable()
	smear = module
	options = resolved
	validate_smear_keys()

	vim.api.nvim_create_user_command("CursorFlairToggle", M.toggle, {})
	vim.api.nvim_create_user_command("CursorFlairHeat", function()
		local status = M.status()
		vim.notify(
			("cursor-flair %s: heat %.2f (about %d WPM), stage %d, sparks %s"):format(
				status.enabled and "on" or "off",
				status.heat,
				math.floor(status.speed + 0.5),
				status.stage,
				status.sparks and "on" or "off"
			)
		)
	end, {})

	if options.enabled then M.enable() end
end

return M

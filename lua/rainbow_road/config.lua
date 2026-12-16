-- Default options and validation.

local M = {}

M.defaults = {
	enabled = true,

	-- The most characters on the road at once. Older ones drop off the end.
	length = 24,

	-- Milliseconds before a typed character has faded back to normal text.
	lifetime = 2500,

	-- Degrees of hue between two neighbouring characters. 360 / spread characters
	-- make one full rainbow, so a smaller number gives a longer, calmer rainbow.
	spread = 15,

	-- Degrees of hue per second that the whole rainbow slides along the road.
	flow = 120,

	-- How rich the colors are, from 0 (grey) to 1 (full color).
	saturation = 0.85,
	brightness = 0.95,

	-- The newest characters get a lane line under them in the opposite color.
	-- "undercurl", "underline" or false. `lane_length` is how many characters.
	lane = "undercurl",
	lane_length = 8,

	-- The newest characters are also bold.
	bold_length = 2,

	filetypes_disabled = {},

	-- How often the screen is updated while the road is showing.
	tick_ms = 40,
}

local function fail(message)
	error("rainbow-road: " .. message, 0)
end

local function number_between(value, name, low, high)
	if type(value) ~= "number" or value < low or value > high then
		fail("`" .. name .. "` must be a number from " .. low .. " to " .. high)
	end
end

local function whole(value, name, low, high)
	number_between(value, name, low, high)
	if value % 1 ~= 0 then fail("`" .. name .. "` must be a whole number") end
end

--- Merge user options into the defaults and validate the result.
function M.resolve(opts)
	opts = opts or {}
	for key in pairs(opts) do
		if M.defaults[key] == nil then fail("unknown option `" .. tostring(key) .. "`") end
	end
	local result = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), vim.deepcopy(opts))

	if type(result.enabled) ~= "boolean" then fail("`enabled` must be true or false") end
	whole(result.length, "length", 1, 400)
	number_between(result.lifetime, "lifetime", 50, 60000)
	number_between(result.spread, "spread", 0, 360)
	number_between(result.flow, "flow", -3600, 3600)
	number_between(result.saturation, "saturation", 0, 1)
	number_between(result.brightness, "brightness", 0, 1)
	whole(result.lane_length, "lane_length", 0, 400)
	whole(result.bold_length, "bold_length", 0, 400)
	whole(result.tick_ms, "tick_ms", 10, 1000)
	if result.lane ~= false and result.lane ~= "undercurl" and result.lane ~= "underline" then
		fail("`lane` must be \"undercurl\", \"underline\" or false")
	end
	if type(result.filetypes_disabled) ~= "table" then fail("`filetypes_disabled` must be a list") end

	return result
end

return M

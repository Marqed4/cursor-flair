-- Colors as "#rrggbb" strings.

local M = {}

local function channels(hex)
	return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
end

--- A color part of the way from `a` to `b`. `t` is 0 to 1.
function M.mix(a, b, t)
	local ar, ag, ab = channels(a)
	local br, bg, bb = channels(b)
	local function part(x, y)
		return math.floor(x + (y - x) * t + 0.5)
	end
	return string.format("#%02X%02X%02X", part(ar, br), part(ag, bg), part(ab, bb))
end

--- The color for a hue in degrees (any number, it wraps), saturation and value from 0 to 1.
function M.hsv(hue, saturation, value)
	hue = (hue % 360) / 60
	local sector = math.floor(hue)
	local fraction = hue - sector
	local p = value * (1 - saturation)
	local q = value * (1 - saturation * fraction)
	local t = value * (1 - saturation * (1 - fraction))
	local r, g, b
	if sector == 0 then
		r, g, b = value, t, p
	elseif sector == 1 then
		r, g, b = q, value, p
	elseif sector == 2 then
		r, g, b = p, value, t
	elseif sector == 3 then
		r, g, b = p, q, value
	elseif sector == 4 then
		r, g, b = t, p, value
	else
		r, g, b = value, p, q
	end
	return string.format("#%02X%02X%02X", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

--- "#rrggbb" for a number such as the `fg` of a highlight group.
function M.from_number(number)
	return string.format("#%06X", number)
end

return M

-- Heat math. No Neovim state here, so it can be tested on its own.
--
-- Heat is measured against the user's typing speed: typing steadily at `wpm`
-- settles around 1. Every typed character adds a fixed amount, and the total
-- halves every `half_life` seconds.

local M = {}

-- Heat approaches its settling point gradually and never quite arrives, so
-- speed thresholds trigger at 85% of it. That is about 4 seconds of typing at
-- the threshold speed with the default half life.
M.REACH = 0.85

--- Characters per second for a WPM value: WPM counts 5 characters as a word.
function M.chars_per_second(wpm)
	return wpm * 5 / 60
end

--- Heat added by one typed character.
function M.gain(wpm, half_life)
	return math.log(2) / (M.chars_per_second(wpm) * half_life)
end

--- Heat left after `seconds` without typing.
function M.decay(value, seconds, half_life)
	return value * 0.5 ^ (seconds / half_life)
end

--- Highest heat allowed. Above 1 only when sparks are set faster than `wpm`.
function M.cap(wpm, spark_wpm)
	if not spark_wpm then return 1 end
	return math.max(1, spark_wpm / wpm)
end

--- Heat level at which sparks start, or nil when sparks are off.
function M.spark_threshold(wpm, spark_wpm)
	if not spark_wpm then return nil end
	return M.REACH * spark_wpm / wpm
end

--- Sparks per second for a heat level, or nil when there are none.
function M.spark_rate(value, wpm, spark_wpm, per_second)
	local threshold = M.spark_threshold(wpm, spark_wpm)
	if not threshold or value < threshold then return nil end
	local top = math.max(M.cap(wpm, spark_wpm), threshold)
	local share = top > threshold and math.min(1, (value - threshold) / (top - threshold)) or 1
	return per_second[1] + (per_second[2] - per_second[1]) * share
end

--- Index of the stage in use. `stages` is sorted by `at`. 0 when none applies.
function M.stage_index(value, stages)
	local found = 0
	for index, stage in ipairs(stages) do
		if value >= stage.at then found = index end
	end
	return found
end

return M

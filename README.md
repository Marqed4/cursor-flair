# cursor-flair

Typing heat for [smear-cursor.nvim](https://github.com/sphamba/smear-cursor.nvim). The faster you type, the hotter your cursor gets: its color shifts, the trail grows and sparks rise. Stop typing and it cools back to your normal smear-cursor settings.

Only typing in insert mode adds heat. Moving around and pasting do not.

## Requirements

- Neovim 0.10.2 or later
- smear-cursor.nvim
- A font with braille characters, for the sparks

## Install with lazy.nvim

```lua
return {
  "Marqed4/cursor-flair",
  -- `opts = {}` switches smear-cursor on. Keep your own settings here if you have them
  dependencies = { { "sphamba/smear-cursor.nvim", opts = {} } },
  event = "VeryLazy",
  opts = {
    wpm = 40, -- your typing speed, see below
  },
}
```

## Find your typing speed

Take a test at <https://www.typingtest.com/> or any other typing test that uses the standard words per minute formula:

```
WPM = (characters typed / 5) / minutes
```

Put your result in `wpm`. Code is usually slower to type than plain English, so lower the number if you rarely reach max heat.

Then set `spark_wpm` to the speed at which you want sparks to start. A low number shows them often. A high number makes them a reward for bursts.

## Stages

Heat 1 means typing steadily at your `wpm`.

| Stage | Heat | Color | Trail |
|---|---|---|---|
| Cold | 0 | yours | yours |
| Warm | 0.40 | orange `#FF8C00` | 3 |
| Hot | 0.65 | yellow `#FFD000` | 6 |
| Max | 0.85 | near white `#FFF4D6` | 10 |

Heat builds gradually. At your full speed you reach the last stage after about 4 seconds.

## Options

Every option has a default, so `setup({})` works.

```lua
require("cursor_flair").setup({
  enabled = true,
  wpm = 40,          -- your typing speed, max heat
  spark_wpm = nil,   -- sparks start here. nil: 65% of wpm. false: no sparks
  half_life = 1.5,   -- seconds to lose half the heat

  -- Your list replaces the default one, so include every stage you want
  stages = {
    { at = 0 },
    { at = 0.40, color = "#FF8C00", trail = 3 },
    { at = 0.65, color = "#FFD000", trail = 6 },
    { at = 0.85, color = "#FFF4D6", trail = 10 },
    -- A stage can also change any smear-cursor option:
    -- { at = 1, color = "#66CCFF", smear = { damping_insert_mode = 0.7 } },
  },

  sparks = {
    amount = 1,                -- quick dial: 0.5 halves the sparks, 2 doubles them
    per_second = { 350, 1400 }, -- at spark_wpm, and at max heat
    per_cell = 6,              -- extra sparks for each cell the cursor moves
    max_count = 600,           -- most sparks on screen at once
    lifetime = 900,            -- longest a spark lasts, in milliseconds
    fade = 0.8,                  -- higher: most sparks die early
    speed = 32,                -- how fast sparks burst out
    jitter = 100,              -- random wobble while flying
    gravity = -12,             -- negative rises, positive falls
    spread = 1,                -- 0: from one point, 1: from the whole cursor
    over_text = false,         -- true draws sparks over characters
    chunky = false,            -- solid block sparks, needs legacy computing symbols
  },

  tint_cursor = false,        -- also color the resting cursor
  filetypes_disabled = {},
  tick_ms = 50,
})
```

The default warm, hot and max stages also set two smear-cursor options (`trailing_stiffness_insert_mode` and `distance_stop_animating_vertical_bar`), because typing moves one cell at a time and the trail would otherwise be hard to see. See [`config.lua`](lua/cursor_flair/config.lua) for the exact values, and copy its `stages` as your starting point if you want to keep them.

## Commands

- `:CursorFlairToggle` turns the effect off and on.
- `:CursorFlairHeat` shows the current heat, which helps when tuning.

## Limits

- Sparks are only drawn over blank cells unless `sparks.over_text` is on, so they are easiest to see at the end of a line.
- `tint_cursor` edits `'guicursor'`. Whether the color updates live depends on your terminal.

## Tests

From the repository root, with smear-cursor.nvim installed by lazy.nvim or named in `SMEAR_CURSOR_PATH`:

```
nvim --headless --clean -l tests/run.lua
```

## License

[MIT](LICENSE)

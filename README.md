# rainbow-road.nvim

The text you just typed becomes a rainbow road. Each new character joins the head of the road in a bright color, and the road trails behind your cursor and fades back into your normal text.

- **A moving rainbow.** Neighbouring characters differ by a few degrees of hue, and the whole rainbow slides along the road while it lasts.
- **A lane line.** The newest characters get a colored undercurl in the opposite color, like the lane markings on a road.
- **A bold head.** The very newest characters are bold.
- **A real fade.** A character fades with age, and also as newer characters push it toward the end of the road. Type fast and the road is long, type slowly and it is short.

Only text you type in insert mode joins the road. When a character has left the road, it has its normal syntax color again. Your text itself is never changed.

It works on its own and needs no other plugins. It colors the text and leaves the cursor alone, so you can use it with or without [smear-cursor.nvim](https://github.com/sphamba/smear-cursor.nvim).

## Install

With [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "Marqed4/rainbow-road.nvim",
  event = "VeryLazy",
  opts = {},
}
```

Needs Neovim 0.10 or newer. A terminal with undercurl support shows the lane as a wavy line. Others show a plain underline or none.

## Options

These are the defaults. Pass only what you want to change.

```lua
require("rainbow_road").setup({
  enabled = true,
  length = 24,         -- most characters on the road at once
  lifetime = 2500,     -- milliseconds until a character has faded away
  spread = 15,         -- degrees of hue between neighbours
  flow = 120,          -- degrees of hue per second the rainbow slides
  saturation = 0.85,
  brightness = 0.95,
  lane = "undercurl",  -- "undercurl", "underline" or false
  lane_length = 8,     -- how many of the newest characters get the lane
  bold_length = 2,     -- how many of the newest characters are bold
  filetypes_disabled = {},
  tick_ms = 40,
})
```

A calmer road: `spread = 6, flow = 30, lane = false`. A wild one: `spread = 40, flow = 400`.

## Commands

- `:RainbowRoad` shows how many characters are on the road.
- `:RainbowRoadToggle` turns it on or off.

## Tests

```
nvim --headless --clean -l tests/run.lua
```

## License

MIT, see [LICENSE](LICENSE).

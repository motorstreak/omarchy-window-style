# Omarchy Window Style

How every window looks, in one place: its border (on or off, a colour from your
theme, width, how solid focused and unfocused), its rounding, its shadow, and
how see-through it is. Set it once for **all windows**, then for each kind of
window only where it should differ:

| Kind | Which windows |
|---|---|
| All windows | Every window: what the others start from |
| Tiled | Ordinary tiled windows |
| Floating | Floating windows |
| Popped out | Windows popped out with Omarchy's `Super + O` (floating, on every workspace): as Floating unless set here |
| Scratchpad | Windows on Omarchy's scratchpad (`Super + S`): as Tiled unless set here, so with borders and gaps between them, which Omarchy's drop-down console takes away |
| Sidebars | Windows of the [Sidebar plugin](https://github.com/motorstreak/omarchy-sidebar), when it's installed |
| Docked | Windows the [Dock plugin](https://github.com/motorstreak/omarchy-dock) docks, when it's installed (`pinned` in the config) |
| Menus | Omarchy's menus, launcher, popups and notifications |

Without this plugin, the Sidebar and Dock plugins keep their own looks.

## Install

```bash
omarchy plugin add https://github.com/motorstreak/omarchy-window-style.git --enable
```

Update with `omarchy plugin update window-style`; if an update changes a `.qml`
file, also run `omarchy restart shell`. Remove it with
`omarchy plugin remove window-style`: windows go back to Omarchy's look.

## The panel

`Super + Alt + W` opens it (and the Sidebar plugin's settings,
`Super + Alt + S` in a sidebar, have a "Window style…" row that opens it on the
Sidebars tab).

- The panel is a fixed window: the kinds (with icons) listed on the left, their settings on the right in groups, scrolling when they do not fit.
- `Tab` / `Shift + Tab` (or a click) switch tabs: All windows, Tiled, Floating,
  Popped out, Scratchpad, Sidebars, Docked, Menus.
- `↑` / `↓` choose a row; `←` / `→` (or a click) change it. A change shows at
  once, but is kept only when saved: the save icon (top right, lit while
  something is unsaved, or `Ctrl + S`) offers **Save for <this theme>** and
  **Save for all themes**. Closing the panel unsaved (`Esc`, a click outside)
  undoes the changes. (The Sidebars tab's dim and margin, "Agent opens as" and
  the bar's Islands switch belong to other plugins and save at once.)
- On a kind's tab, values it takes from All windows are dimmed and marked
  "· all" (or "· Omarchy" where nothing is set); on Popped out, values it takes
  from Floating are marked "· floating", and on Scratchpad, those from Tiled
  "· tiled". Changing one sets it for that
  kind; `Backspace` hands it back.
- **Looks per theme**: each Omarchy theme remembers its own look. The line
  under the title says whose look you're changing. A theme you haven't
  changed uses the look all themes share; your first change while it's in use
  gives it its own (a copy of the shared look with that change), saved for
  that theme only. Switching theme switches look. **Save for all themes**
  makes the look in use every theme's: the custom looks of all other themes
  are deleted. How new windows open, the mode keys, the titlebars and the
  border animation are the same for every theme.
- **Glass** (All windows): Omarchy's Glassy windows, switched on and off
  here (`omarchy hyprland window transparency glassy` / `transparent`), so
  see-through windows blur what is behind them. Blur (0 to 100, Omarchy's is
  20) and Dim (0 to 100, Omarchy's is 25; 0 keeps it bright) set how frosted
  the glass is, for the glassy bar, dock and menus too. How see-through each
  window is stays the Window opacity rows; browsers stay solid, focused or not.
  Hyprland's opacity fades a whole window, text included: Keep text solid
  makes every window solid and gives terminals (kitty, Ghostty, foot) a
  see-through background of their own instead (Terminal background), so the
  glass shows behind crisp text. It adds an include line to kitty.conf and
  foot.ini once (window-style.conf / window-style.ini); foot takes it in new
  windows. Frost the wallpaper blurs the wallpaper too, always or while a window has
  focus (a click on the desktop takes focus off the windows and clears it;
  video wallpapers aren't frosted; switching workspace or layout hands
  keyboard focus straight back to the windows), with its own Wallpaper blur. The same for
  every theme.
- **Titlebar** (All windows): the titlebars Omarchy gives windows on a
  floating workspace. Button style (Omarchy's own, Nerd Font icon sets, or
  the Mac's traffic lights, also in the theme's accent; every style covers
  all four buttons: minimize, maximize, tile and close), buttons side
  (right, or left in the Mac's order, tile last), button size, titlebar height, edge
  padding, and whether the buttons show always or only while the pointer is
  over them, and the titlebar's colour (Omarchy's, made readable; the
  theme's background, so it blends with the terminal; any theme colour or
  your own), and browsers' titlebars in their tab strip's colour (read off a
  focused browser's tab strip, remembered per theme; the theme's Chromium
  seed until then). Omarchy adds the buttons while the config loads, so these go in
  `~/.config/hypr/window-style-titlebar.lua`, which a line the plugin adds to
  `hyprland.lua` loads first.
- **Gradient borders of your own** (Border): First, Second and Third colour,
  each with its own opacity, and the gradient's angle (either extra colour
  makes it a gradient). Sidebars and docked windows keep the first colour.
- **Your own colours**: on any colour row, the swatch (or `#`) opens a picker
  under it (saturation/brightness square, hue strip), or type six hex digits
  and `Enter`. Saved as "#rrggbb", whatever the theme.
- **Animate gradient** (Border): a theme whose border is a gradient (Labra's)
  shows all of it, not only its first colour, and it can turn around the
  focused window: off, slow, medium or fast, on a loop or once per focus.
- **Theme**, at the top of each tab: the Omarchy theme that kind takes its
  colours from. The first choice, "Omarchy's", follows the theme Omarchy is
  using (and changes with it); it's what a tab has until you pick another. A sidebar given a theme of its
  own (the Sidebar plugin's `Super + Alt + T`) keeps that one.
- Border colours come from the tab's theme, with a swatch: first "theme's
  border", the border colours the theme itself sets (in its `hyprland.conf` or
  its `colors.toml`, focused and unfocused), then its accent, its text colour,
  and the palette's six colours, plain and bright. A palette colour follows the slot into other themes ("palette 2" is
  green in most), also in themes that only name their colours.
- The Sidebars tab also has **Dim behind** (how much the rest of the screen
  dims while a sidebar shows) and **Margin** (its gap to the screen edges and
  the bar). They're the Sidebar plugin's own options, which its settings
  (`Super + Alt + S`) then leave to this panel: shown at once and saved into
  `~/.config/omarchy/sidebar.lua`; the tab's reset leaves them.
- The Scratchpad tab also has **Height** (how much of the screen it drops
  down over, 30% to 100%; Omarchy's is 50%), **Gaps between windows** and
  **Gaps to screen edges** (unset: as on other workspaces). Its rounding is always Tiled's: Hyprland rounds tiled windows
  as one.
- The bottom row resets the tab (on All windows: everything, back to Omarchy's
  look): `Enter` (or a click) twice; the arrows never reset. It's greyed out,
  and skipped, when the tab has nothing set.

The **Menus** tab styles Omarchy's own menus, launcher, popups and
notifications: theme, border, its colour, width and opacity, and how solid
their background is. They aren't windows, so it writes these into
`~/.config/omarchy/shell.toml` (its `[menu]`, `[launcher]`, `[popups]` and
`[notifications]` sections; everything else there is left alone), which the
shell picks up at once. Their rounding is shown but not set there: the shell
has one rounding for everything it draws, tiled windows'.

Shadows have one look for every window, as Hyprland allows only one: set it on
All windows (a **glow** in the accent colour, or a faint dark **shadow**, its
size and strength, and whether unfocused windows have one too or only the
focused window); each kind only turns it on or off.

The **Terminal** tab has effects for [Ghostty](https://ghostty.org), made
with its custom shaders: a **Cursor trail** (a fading streak follows the
cursor when it jumps two or more cells, like Kitty's `cursor_trail`) and a
**Bloom** (text and the cursor glow softly), with its strength and size. The
glow takes the text's colour against the theme's background, so it brightens
on dark themes and stays soft on light ones. The plugin writes the shaders
(from its `ghostty/` folder, values filled in) to
`~/.local/state/omarchy-window-style/ghostty/` and lists them in
`~/.config/ghostty/window-style`; the first time an effect is turned on it
adds `config-file = ?window-style` to the end of `~/.config/ghostty/config`
(written through, so a dotfiles link stays a link). Open Ghostty windows
reload at once (SIGUSR2). Both cost GPU time: the trail keeps Ghostty
animating while it's focused, and the bloom samples around every pixel.

## The file

The panel saves to `~/.config/omarchy/window-style.lua`, which you can also
edit (then reload Hyprland). The panel writes it whole, so comments in it
aren't kept.

```lua
return {
  all = {
    border_size = 6,
    rounding = 32,
    border_colour = "accent",          -- "theme" (the theme's own), "accent", "foreground", "color1".."color15", "green"...
    border_opacity = 0.7,              -- 0 to 1
    border_colour_unfocused = "theme",
    border_opacity_unfocused = 0.35,
  },
  floating = { rounding = 20 },        -- only what differs from all windows
  sidebars = { border_colour = "color2", border_opacity = 1 },
  pinned = { border = false, shadow = true },
  tiled = { gaps = 8, gaps_out = 16 },  -- between tiled windows, and to the screen's edges
  scratchpad = { height = 0.75, gaps = 10 }, -- only what differs from tiled windows
  menus = { border_size = 3, background_opacity = 0.95 },
  shadow_look = "glow",                -- or "shadow"
  shadow_size = 6,
  shadow_opacity = 0.2,
  shadow_unfocused = false,            -- only the focused window has a shadow
  open_as = "workspace",               -- or "tiled", "floating", "popped" (Super + O's), "docked" (Dock plugin)
  terminal_trail = true,               -- Ghostty: cursor trail
  terminal_bloom = true,               -- Ghostty: bloom
  terminal_bloom_strength = 0.35,      -- 0 to 1
  terminal_bloom_size = 6,             -- pixels
  mission_blur = 42,                   -- Mac Mission Control plugin's backdrop, 0 to 100: blur,
  mission_frost = 12,                  --   the pale frost over it,
  mission_dim = 15,                    --   and the dark over that (same for every theme)
  glass_blur = 20,                     -- Glassy windows: blur, 0 to 100 (Omarchy's is 20)
  glass_dim = 25,                      --   and how much darker, 0 to 100 (Omarchy's is 25)
  glass_wallpaper = "focus",           -- frost the wallpaper too: "off", "focus" (a window has focus), "always"
  glass_wallpaper_blur = 30,           --   how frosted, 0 to 100
  glass_text_solid = true,             -- windows solid; terminals' backgrounds see-through instead
  glass_terminal_opacity = 0.75,       --   how opaque those backgrounds are, 0 to 1
  all = { border_colour = "accent", border_colour_2 = "#33ccff", border_opacity_2 = 0.6, border_angle = 90 },
  border_animation = "medium",         -- "off", "slow", "medium", "fast": a gradient border turning
  border_animation_repeat = "loop",    -- or "once": one turn per focus
  titlebar_buttons = "traffic-lights", -- "omarchy", "outline", "thin", "bold", "circled", "circled-filled",
                                       -- "boxed", "boxed-filled", "traffic-lights", "traffic-lights-accent"
  titlebar_side = "right",             -- or "left" (the Mac's order)
  titlebar_button_size = 14,           -- Omarchy's are 20
  titlebar_height = 36,                -- Omarchy's is 30
  titlebar_padding = 18,               -- Omarchy's is 10
  titlebar_icons = "hover-buttons",    -- or "always"
  titlebar_colour = "background",      -- "" (Omarchy's), "background", a theme colour, or "#rrggbb"
  titlebar_browser = true,             -- Chromium-based browsers: titlebar in their tab strip's colour
  titlebar_opacity = 0.8,              -- 0 to 1, blurred below 1; -1 (default): as the windows' opacity
  themes = {                           -- looks of themes changed in the panel, by folder name
    ["tokyo-night"] = {
      all = { rounding = 12, opacity_unfocused = 0.7 },
      shadow_look = "shadow",
    },
  },
}
```

Everything outside `themes` but `open_as` and the mode keys is the shared
look. A theme in `themes` has a whole look of its own (kinds, shadows,
terminal effects); it doesn't take anything from the shared one.

`open_as` is how new windows open: as their workspace's layout says
("workspace": Omarchy's Super + L, so a floating workspace floats them and a
tiled or scrolling one tiles them), tiled (Omarchy's way), floating (centred,
at their own size; Super + T tiles one), popped out as Super + O does, or
docked to a screen edge (needs the [Dock plugin](https://github.com/motorstreak/omarchy-dock)).
Dialogs float either way, and only windows opening tiled on a regular
workspace pop out or dock (not a sidebar's or the scratchpad's). The Agent
Sidebar plugin's windows open as its own `open_as` says. The panel shows it on
All windows as "Open new windows as". The old `open_floating = true` still
reads as `open_as = "floating"`.

### Mode keys

With `mode_keys = true`, one set of keys sets a window's mode, and each key
only ever puts a window *into* its mode (pressing it again does nothing):

| Key | Does |
|---|---|
| `key_mode` (Super + Alt + M) | the workspace between tiled and floating (Omarchy's layouts; Super + L still cycles in scrolling); on a popped, docked or drawer window: back to its workspace's mode |
| `key_pop` (Super + Alt + O) | pops the window out (your `pop-window` if you have one, else Omarchy's) |
| `key_dock` (Super + Alt + P) | docks it to the screen edge (Dock plugin) |
| `key_drawer` (Super + Alt + B) | makes it a drawer (Sidebar plugin) |

From one of those modes to another, the window leaves the first and enters
the second. On the scratchpad, `key_mode` floats or tiles just that window.
None of the default keys is one of Omarchy's, so Omarchy's own Super + T and
Super + O keep working. Set `key_mode = "SUPER + T"` to take that key over
instead; the Sidebar plugin (0.41.0 and later) then leaves Super + T alone.

```lua
mode_keys = true,
```

A floating window that opens bigger than its screen's visible area (the screen
less the bar, Omarchy's outer gap and the border) is shrunk to fit and
centred, whatever `open_as` says. Apps that remember a size from a bigger
screen, like Chrome, would otherwise open running off the edge.

Each kind (`all`, `tiled`, `floating`, `popped`, `scratchpad`, `sidebars`, `pinned`, `menus`) takes: `theme`
(a theme's folder name, or "current": Omarchy's), `border`
(false: none), `border_size`, `border_colour`, `border_colour_unfocused`,
`border_opacity`, `border_opacity_unfocused`, `rounding`, `shadow`,
`opacity`, `opacity_unfocused` (the window, 0.5 to 1; only windows Omarchy
makes see-through, as apps that should stay solid opt out). `menus` also
takes `background_opacity` (0 to 1), and ignores the window-only options
(rounding, shadow, opacity). `all` and `tiled` also take `gaps` (pixels
between tiled windows) and `gaps_out` (around them, to the screen's edges):
Hyprland's own gaps, Omarchy's 5 and 10 where unset, and left alone while
Omarchy's no-gaps toggle (`Super + Shift + Backspace`) is on. `scratchpad`
also takes `height` (0.3 to 1, the share of the screen it covers) and its own
`gaps` and `gaps_out` (otherwise tiled windows'), and ignores `rounding`.

## How it works

Its service loads `hypr/style.lua` into the running Hyprland with `hyprctl
eval`, at start and after every config reload (the same loader as the Sidebar
plugin's). Tiled windows get Hyprland's own settings; floating ones a window
rule for what differs, and their rounding set on each as it floats (rules can't
round past 20); popped-out ones rules on Omarchy's `pop` tag, made after the
floating ones; the scratchpad Omarchy's workspace rule on it given back its
borders, gaps and edge gaps (the console's height set by its bottom gap, as Omarchy does) (again whenever Omarchy remakes it, as the screens change),
and rules on the workspace for what differs from tiled; sidebars and docked windows are styled by their plugins, which
ask `window_style.look(kind)`, and hand back the windows they let go of
(`window_style.adopt(window)`). A window's border colour, once set on it, can't
go back to the theme's, so popped-out and handed-back windows get their kind's
colours set on them here, as those change and across reloads (a theme change
reloads): they're listed in `~/.local/state/omarchy-window-style/framed`. It
alone switches Hyprland's shadows on or off.

## Requirements

Omarchy with Hyprland's Lua config (tested on Hyprland 0.56).

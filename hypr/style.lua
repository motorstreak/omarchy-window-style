-- Omarchy Window Style
--
-- How every window looks: its border (on or off, colour from the theme, width,
-- how solid focused and unfocused), its rounding, its shadow, and how
-- see-through it is. Set once for all windows, and for each kind of window
-- (tiled, floating) only where it should differ: each kind takes the values
-- of `all` it doesn't set itself.
--
--   tiled      Hyprland's own settings (every window starts from these)
--   floating   a window rule for floating windows, and the rounding set on
--              each one as it floats (rules can't round past 20)
--   popped     windows popped out with Omarchy's SUPER + O (tagged "pop"): as
--              floating ones unless set here (it takes floating's values,
--              not all's), by rules on the tag
--   scratchpad windows on Omarchy's scratchpad (SUPER + S): as tiled ones
--              unless set here (it takes tiled's values), by rules on the
--              workspace, and the space between them (Omarchy's has none)
--
--   sidebars   (the Sidebar plugin) and
--   pinned     (the Dock plugin) style their windows when they take them in,
--              asking `window_style.look(kind)` for how
--
-- Shadows are this plugin's alone: Hyprland has one switch and look for every
-- window, which the Sidebar and Dock plugins leave to it when it's installed.
--
-- Loaded into the running Hyprland by Service.qml with WINDOW_STYLE_DIR set to
-- the plugin folder. Options are set in ~/.config/omarchy/window-style.lua (a
-- Lua file returning a table like `defaults`); anything not there keeps
-- Omarchy's look.

if WINDOW_STYLE_LOADED then
  return
end
if WINDOW_STYLE_DIR == nil then
  error("set WINDOW_STYLE_DIR to the plugin folder before loading style.lua")
end
WINDOW_STYLE_LOADED = true

local home = os.getenv("HOME")
local state_home = os.getenv("XDG_STATE_HOME")
-- Changes made in the panel preview at once but are saved only with its Save
-- (this theme, or every theme); closing it without saving undoes them. A
-- preview that needs a config load (titlebar buttons, height) keeps the
-- unsaved state here meanwhile, loaded instead of the saved file. In the
-- runtime directory, so a logout drops it.
local pending_file = (os.getenv("XDG_RUNTIME_DIR") or ("/run/user/" .. (os.getenv("UID") or "1000"))) .. "/window-style-pending.lua"
local dirty = false
if state_home == nil or state_home == "" then
  state_home = home .. "/.local/state"
end
local quote = o.shell_quote

local function notify(message)
  hl.exec_cmd("notify-send -a 'Window Style' -- 'Window Style' " .. quote(message))
end

local reported = {}
local function guard(context, fn)
  return function(...)
    local ok, err = pcall(fn, ...)
    if not ok then
      local message = context .. ": " .. tostring(err)
      if not reported[message] then
        reported[message] = true
        notify(message)
      end
    end
  end
end

-- Config -----------------------------------------------------------------------

-- What a kind of window can set. Left out (nil), a value comes from `all`, and
-- left out there, it stays Omarchy's (its theme's colours, its 2 px border,
-- square corners, its slight see-through).
local OPTIONS = {
  -- An Omarchy theme (its folder name) to take this kind's colours from, or
  -- "current" for the one in use.
  theme = "string",
  border = "boolean", -- false: no border
  border_size = "number", -- in pixels
  -- A colour from the theme's colors.toml: "accent", "foreground", a palette
  -- slot ("color1" ... "color15"), a colour name ("green", "cyan", ...), or
  -- "theme" for the theme's own border colour (focused, or unfocused).
  border_colour = "string",
  border_colour_unfocused = "string",
  -- More colours for a gradient border (focused): the first is border_colour,
  -- then these ("none" or unset: a single colour), at border_angle degrees.
  border_colour_2 = "string",
  border_colour_3 = "string",
  border_angle = "number",
  -- Their own opacity, 0 to 1 (unset: the first colour's).
  border_opacity_2 = "number",
  border_opacity_3 = "number",
  border_opacity = "number", -- 0 (clear) to 1 (solid)
  border_opacity_unfocused = "number",
  rounding = "number", -- corner radius in pixels; 0 for square
  shadow = "boolean",
  opacity = "number", -- the window itself, 0.1 to 1
  opacity_unfocused = "number",
  -- Menus and the bar only: how solid their background is, 0 to 1.
  background_opacity = "number",
  -- The scratchpad only: the space between its windows, and between them and
  -- the screen's edges (its top and sides), in pixels.
  gaps = "number",
  gaps_out = "number",
  -- The scratchpad only: how much of the usable screen it covers, from the
  -- top, 0.3 to 1 (Omarchy's is 0.5).
  height = "number",
}
-- `bar` is Omarchy's bar (its background) and the Island Bar plugin's islands
-- (their border and rounding); unlike the others it takes nothing from `all`
-- but the theme.
local KINDS = { "all", "tiled", "floating", "popped", "scratchpad", "sidebars", "pinned", "menus", "bar" }
-- The options for every window at once.
local GLOBALS = { "shadow_look", "shadow_size", "shadow_opacity", "shadow_unfocused", "open_as",
  "mode_keys", "key_mode", "key_pop", "key_dock", "key_drawer",
  "terminal_trail", "terminal_bloom", "terminal_bloom_strength", "terminal_bloom_size",
  "mission_blur", "mission_frost", "mission_dim",
  "glass_blur", "glass_dim", "glass_wallpaper", "glass_wallpaper_blur", "glass_text_solid", "glass_terminal_opacity",
  "titlebar_buttons", "titlebar_button_size", "titlebar_height", "titlebar_icons", "titlebar_fade", "titlebar_side", "titlebar_padding", "titlebar_colour", "titlebar_browser", "titlebar_opacity",
  "border_animation", "border_animation_repeat" }
local TITLEBAR = { "titlebar_buttons", "titlebar_button_size", "titlebar_height", "titlebar_icons", "titlebar_fade", "titlebar_side", "titlebar_padding", "titlebar_colour", "titlebar_browser", "titlebar_opacity" }
local TERMINAL = { "terminal_trail", "terminal_bloom", "terminal_bloom_strength", "terminal_bloom_size" }
local MISSION = { "mission_blur", "mission_frost", "mission_dim" }
local GLASS = { "glass_blur", "glass_dim", "glass_wallpaper", "glass_wallpaper_blur", "glass_text_solid", "glass_terminal_opacity" }
local GLASS_WALLPAPER = { off = true, focus = true, always = true }
local is_global = {}
for _, k in ipairs(GLOBALS) do
  is_global[k] = true
end
-- The globals that are part of a look (the rest is behaviour: how windows
-- open, the keys), so each theme remembers its own.
local LOOK_GLOBALS = { "shadow_look", "shadow_size", "shadow_opacity", "shadow_unfocused",
  "terminal_trail", "terminal_bloom", "terminal_bloom_strength", "terminal_bloom_size" }
-- The titlebar settings are the same for every theme (a theme shuffle keeps
-- the buttons where they are); "Reset everything" still resets them.
local is_look_global = {}
for _, k in ipairs(LOOK_GLOBALS) do
  is_look_global[k] = true
end

local defaults = {
  all = {},
  tiled = {},
  floating = {},
  popped = {},
  scratchpad = {},
  sidebars = {},
  pinned = {},
  menus = {},
  bar = {},
  -- One shadow look for every window (Hyprland has one): "glow", in the
  -- theme's accent colour, or "shadow", large, faint and dark.
  shadow_look = "glow",
  shadow_size = 6, -- its reach in pixels
  shadow_opacity = 0.2, -- 0 (clear) to 1 (solid)
  shadow_unfocused = true, -- false: only the focused window has one
  -- How new windows open: "tiled", "floating" (centred, at their own size;
  -- SUPER + T tiles one), "popped" (as SUPER + O pops one out) or "docked"
  -- (the Dock plugin), or "workspace": as the workspace's own layout says
  -- (Omarchy's SUPER + L: floating on a floating workspace, tiled on the
  -- rest). Dialogs float either way; the Agent Sidebar plugin's
  -- windows open as its own open_as says.
  open_as = "tiled",
  -- One set of keys for a window's mode. key_mode switches the workspace
  -- between tiled and floating, or brings a popped, docked or drawer window
  -- back to it; key_pop / key_dock / key_drawer put the window in that mode
  -- (from any other), and do nothing when it's in it already. Off: Omarchy's,
  -- the Dock's and the Sidebar's own keys, each a toggle.
  mode_keys = false,
  -- None of these is one of Omarchy's keys, so its SUPER + T and SUPER + O stay
  -- as they are.
  key_mode = "SUPER + ALT + M",
  key_pop = "SUPER + ALT + O",
  key_dock = "SUPER + ALT + P", -- the Dock plugin's
  key_drawer = "SUPER + ALT + B", -- the Sidebar plugin's (its convert)
  -- Ghostty's effects (custom shaders): a cursor trail like Kitty's, and a
  -- soft bloom around text (its strength 0 to 1, its reach in pixels).
  terminal_trail = false,
  terminal_bloom = false,
  terminal_bloom_strength = 0.35,
  terminal_bloom_size = 6,
  -- The Mac Mission Control plugin's backdrop, each 0 to 100: how blurred the
  -- wallpaper behind its windows is, the pale frost over it, and the dark
  -- over that. The same for every theme.
  mission_blur = 42,
  mission_frost = 12,
  mission_dim = 15,
  -- Omarchy's Glassy windows (and glassy bar, dock and menus): how blurred
  -- what shows through is, and how much darker, each 0 to 100. The defaults
  -- are Omarchy's own (blur size 4, 2 passes, brightness 0.75). The same for
  -- every theme, like the Glassy switch itself.
  glass_blur = 20,
  glass_dim = 25,
  -- The wallpaper frosted too (the shell draws a blurred copy over it): "off",
  -- "focus" (while a window has focus; a click on the desktop clears it) or
  -- "always"; and how frosted, 0 to 100.
  glass_wallpaper = "off",
  glass_wallpaper_blur = 30,
  -- Hyprland's opacity fades a whole window, its text too. On, every window
  -- is solid and terminals (kitty, Ghostty, foot) draw a see-through
  -- background of their own instead, under solid text, this opaque (0 to 1).
  glass_text_solid = false,
  glass_terminal_opacity = 0.75,
  -- The titlebars Omarchy gives windows on a floating workspace: the style of
  -- their minimize, maximize and close buttons ("omarchy": its own thin
  -- characters; the rest Nerd Font icons, see TITLEBAR_STYLES), their size,
  -- the bar's height, when the buttons show ("always", "hover-buttons": while
  -- the pointer is over one, "hover-bar": anywhere on the bar) and how long
  -- they take to fade in and out (ms). Hover over the bar and the fade need
  -- Omarchy's titlebars plugin with icon_hover_area and icon_fade_ms.
  titlebar_buttons = "omarchy",
  titlebar_button_size = 20,
  titlebar_height = 30,
  titlebar_icons = "always", -- "hover-bar" and the fade need the newer plugin
  titlebar_fade = 0,
  -- Which end of the titlebar the buttons sit at: "right" (Omarchy's) or
  -- "left", in the Mac's order there (close, minimize, maximize).
  titlebar_side = "right",
  -- The space between the bar's ends and its title and buttons (Omarchy's 10).
  titlebar_padding = 10,
  -- The titlebar's colour: "" (Omarchy's, made readable), "background" (the
  -- theme's, as the terminal), another theme colour's name, or "#rrggbb".
  titlebar_colour = "",
  -- Chromium-based browsers' titlebars in their tab strip's colour (the
  -- theme's chromium.theme, which Omarchy gives them), not titlebar_colour.
  titlebar_browser = false,
  -- How solid the titlebar is, 0 to 1 (its title and buttons stay solid);
  -- below 1 it blurs what shows through. -1: as the windows (floating ones'
  -- opacity, the setting, even while "Keep text solid" keeps them solid).
  titlebar_opacity = -1,
  -- A gradient border (a theme's, like Labra's) turning around each window:
  -- "off", or once every "slow" 10 s, "medium" 6 s, "fast" 2.5 s (Hyprland's
  -- borderangle animation, looped).
  border_animation = "off",
  -- "loop": it keeps turning; "once": one turn each time a window is focused.
  border_animation_repeat = "loop",
}
local BORDER_ANIMATION = { off = 0, slow = 100, medium = 60, fast = 25 } -- Hyprland: at most 100
local TITLEBAR_STYLES = {
  -- minimize, maximize, close, tile (Omarchy's fourth button, ◫, since 4.6)
  outline = { 0xf0374, 0xf0131, 0xf0156, 0xf10ab },
  thin = { 0xeaba, 0xeab9, 0xeab8, 0xeb56 },
  bold = { 0xf068, 0xf2d0, 0xf00d, 0xf0db },
  circled = { 0xf0377, 0xf0419, 0xf015a, 0xf1396 },
  ["circled-filled"] = { 0xf0376, 0xf0417, 0xf0159, 0xf1396 },
  boxed = { 0xf06f2, 0xf0704, 0xf0158, 0xf10ab },
  ["boxed-filled"] = { 0xf0375, 0xf0416, 0xf0157, 0xf10aa },
}
-- The Mac's traffic lights: round buttons in these colours (minimize,
-- maximize, close, tile; "accent": close in the theme's accent), their symbol
-- shown while the pointer is over them, grey on unfocused windows. The Mac has
-- no fourth light: tile gets a blue one.
local TITLEBAR_LIGHTS = {
  ["traffic-lights"] = { "f5bf4f", "61c554", "ed6a5e", "5aa2f0" },
  ["traffic-lights-accent"] = { "8a8a84", "8a8a84", "accent", "8a8a84" },
}
local TITLEBAR_ICONS = { always = true, ["hover-buttons"] = true, ["hover-bar"] = true }
local OPEN_AS = { tiled = true, floating = true, popped = true, docked = true, workspace = true }

local raw_themes
local config = { all = {}, tiled = {}, floating = {}, popped = {}, scratchpad = {}, sidebars = {}, pinned = {}, menus = {}, bar = {} }
for k, v in pairs(defaults) do
  if type(v) ~= "table" then
    config[k] = v
  end
end

do
  local problems = {}
  local pf = io.open(pending_file, "r")
  if pf then
    pf:close()
    dirty = true
  end
  local chunk, load_err = loadfile(dirty and pending_file or (home .. "/.config/omarchy/window-style.lua"))
  local overrides = {}
  if chunk then
    local ok, result = pcall(chunk)
    if not ok then
      problems[#problems + 1] = tostring(result)
    elseif type(result) ~= "table" then
      problems[#problems + 1] = "the file must return a table"
    else
      overrides = result
    end
  elseif load_err and not load_err:find("No such file", 1, true) then
    problems[#problems + 1] = load_err
  end
  -- Each theme's own look (see "Looks per theme" below), read after the rest.
  raw_themes = overrides.themes
  overrides.themes = nil
  -- Before 0.14.0: open_floating = true (or false), now open_as.
  if overrides.open_floating ~= nil then
    if overrides.open_as == nil and type(overrides.open_floating) == "boolean" then
      overrides.open_as = overrides.open_floating and "floating" or "tiled"
    end
    overrides.open_floating = nil
  end
  for k, v in pairs(overrides) do
    if config[k] ~= nil and type(config[k]) == "table" then
      if type(v) ~= "table" then
        problems[#problems + 1] = k .. " must be a table"
      else
        for option, value in pairs(v) do
          if OPTIONS[option] == nil then
            problems[#problems + 1] = "unknown option " .. k .. "." .. tostring(option)
          elseif type(value) ~= OPTIONS[option] then
            problems[#problems + 1] = k .. "." .. option .. " must be a " .. OPTIONS[option]
          else
            config[k][option] = value
          end
        end
      end
    elseif config[k] == nil then
      problems[#problems + 1] = "unknown option " .. tostring(k)
    elseif type(v) ~= type(config[k]) then
      problems[#problems + 1] = k .. " must be a " .. type(config[k])
    else
      config[k] = v
    end
  end
  if config.shadow_look ~= "glow" and config.shadow_look ~= "shadow" then
    problems[#problems + 1] = 'shadow_look must be "glow" or "shadow"'
    config.shadow_look = "glow"
  end
  if config.titlebar_buttons ~= "omarchy" and not TITLEBAR_STYLES[config.titlebar_buttons] and not TITLEBAR_LIGHTS[config.titlebar_buttons] then
    problems[#problems + 1] = 'titlebar_buttons must be "omarchy", "outline", "thin", "bold", "circled", "circled-filled", "boxed", "boxed-filled", "traffic-lights" or "traffic-lights-accent"'
    config.titlebar_buttons = "omarchy"
  end
  if BORDER_ANIMATION[config.border_animation] == nil then
    problems[#problems + 1] = 'border_animation must be "off", "slow", "medium" or "fast"'
    config.border_animation = "off"
  end
  if config.border_animation_repeat ~= "loop" and config.border_animation_repeat ~= "once" then
    problems[#problems + 1] = 'border_animation_repeat must be "loop" or "once"'
    config.border_animation_repeat = "loop"
  end
  if config.titlebar_side ~= "right" and config.titlebar_side ~= "left" then
    problems[#problems + 1] = 'titlebar_side must be "right" or "left"'
    config.titlebar_side = "right"
  end
  if not TITLEBAR_ICONS[config.titlebar_icons] then
    problems[#problems + 1] = 'titlebar_icons must be "always", "hover-buttons" or "hover-bar"'
    config.titlebar_icons = "always"
  end
  if not OPEN_AS[config.open_as] then
    problems[#problems + 1] = 'open_as must be "tiled", "floating", "popped", "docked" or "workspace"'
    config.open_as = "tiled"
  end
  if #problems > 0 then
    notify("Problems in ~/.config/omarchy/window-style.lua: " .. table.concat(problems, "; "))
  end
  -- The bar not styled here yet: what shell.toml's [bar] already says is taken
  -- as its look (so it isn't written away), and kept from the next save.
  if overrides.bar == nil then
    local f = io.open(home .. "/.config/omarchy/shell.toml", "r")
    local text = f and f:read("a") or ""
    if f then
      f:close()
    end
    local bar = ("\n" .. text):match("\n%s*%[bar%]%s*\n(.-)\n%s*%[") or ("\n" .. text):match("\n%s*%[bar%]%s*\n(.*)$") or ""
    local function number(key)
      return tonumber(("\n" .. bar):match("\n%s*" .. key:gsub("%-", "%%-") .. "%s*=%s*([%d.]+)"))
    end
    config.bar.background_opacity = number("background-alpha")
    config.bar.border_opacity = number("border-alpha")
    config.bar.border_size = number("border-width")
    config.bar.rounding = number("island-radius")
  end
end

-- Looks per theme -------------------------------------------------------------------
--
-- A look is every kind's options and the look globals (shadows, terminal
-- effects). The file's own is the shared look; `themes` holds the looks of the
-- themes changed in the panel while in use, by folder name. A theme without
-- one uses the shared look; the first change made while it's in use copies
-- the look it had into it, so from then on it is its own (and a theme switch
-- reloads Hyprland, which loads this again with the new theme's).
local function look_of(src)
  local look = {}
  for _, kind in ipairs(KINDS) do
    look[kind] = {}
    for option, v in pairs(src[kind] or {}) do
      look[kind][option] = v
    end
  end
  for _, k in ipairs(LOOK_GLOBALS) do
    look[k] = src[k]
  end
  return look
end
local function use_look(look)
  for _, kind in ipairs(KINDS) do
    config[kind] = {}
    for option, v in pairs(look[kind] or {}) do
      config[kind][option] = v
    end
  end
  for _, k in ipairs(LOOK_GLOBALS) do
    if look[k] == nil then
      config[k] = defaults[k]
    else
      config[k] = look[k]
    end
  end
end

local shared_look = look_of(config)
local current_theme = ""
do
  local f = io.open(state_home .. "/omarchy/current/theme.name", "r")
  if f then
    current_theme = (f:read("l") or ""):match("^%s*(.-)%s*$")
    f:close()
  end
end
local theme_looks = {}
do
  local problems = {}
  if raw_themes ~= nil and type(raw_themes) ~= "table" then
    problems[#problems + 1] = "themes must be a table"
  elseif raw_themes then
    for name, t in pairs(raw_themes) do
      if type(name) ~= "string" or type(t) ~= "table" then
        problems[#problems + 1] = "themes." .. tostring(name) .. " must be a table"
      else
        local look = look_of({})
        for k, v in pairs(t) do
          local where = "themes." .. name .. "." .. tostring(k)
          if look[k] ~= nil and type(look[k]) == "table" then
            if type(v) ~= "table" then
              problems[#problems + 1] = where .. " must be a table"
            else
              for option, value in pairs(v) do
                if OPTIONS[option] == nil then
                  problems[#problems + 1] = "unknown option " .. where .. "." .. tostring(option)
                elseif type(value) ~= OPTIONS[option] then
                  problems[#problems + 1] = where .. "." .. option .. " must be a " .. OPTIONS[option]
                else
                  look[k][option] = value
                end
              end
            end
          elseif is_global[k] and not is_look_global[k] then
            problems[#problems + 1] = where .. " is the same for every theme: set it outside themes"
          elseif not is_look_global[k] then
            problems[#problems + 1] = "unknown option " .. where
          elseif type(v) ~= type(defaults[k]) then
            problems[#problems + 1] = where .. " must be a " .. type(defaults[k])
          elseif k == "shadow_look" and v ~= "glow" and v ~= "shadow" then
            problems[#problems + 1] = where .. ' must be "glow" or "shadow"'
          else
            look[k] = v
          end
        end
        theme_looks[name] = look
      end
    end
  end
  if #problems > 0 then
    notify("Problems in ~/.config/omarchy/window-style.lua: " .. table.concat(problems, "; "))
  end
  if theme_looks[current_theme] then
    use_look(theme_looks[current_theme])
  end
end

-- A kind's value for an option: its own, else all windows'.
local function value(kind, option)
  local v = config[kind][option]
  if v == nil and kind == "popped" then
    return value("floating", option)
  end
  if v == nil and kind == "scratchpad" then
    return value("tiled", option)
  end
  if v == nil and (kind ~= "bar" or option == "theme") then
    v = config.all[option]
  end
  return v
end

-- Colours ----------------------------------------------------------------------

local theme_colors = ""
do
  local f = io.open(state_home .. "/omarchy/current/theme/colors.toml", "r")
  if f then
    theme_colors = "\n" .. f:read("a")
    f:close()
  end
end
-- The slots behind colour names, for themes that only give the palette.
local PALETTE = {
  red = "color1", green = "color2", yellow = "color3", blue = "color4", magenta = "color5", cyan = "color6",
  bright_red = "color9", bright_green = "color10", bright_yellow = "color11",
  bright_blue = "color12", bright_magenta = "color13", bright_cyan = "color14",
}
-- And the other way round, for themes that only name them ("color2" is
-- "green").
local SLOT_NAME = {}
for name, slot in pairs(PALETTE) do
  SLOT_NAME[slot] = name
end
local function colour_in(colors, name)
  -- A colour of your own, "#rrggbb", whatever the theme.
  local own = type(name) == "string" and name:match("^#(%x%x%x%x%x%x)$")
  if own then
    return own:lower()
  end
  local pattern = '%s*=%s*"#?(%x%x%x%x%x%x)"'
  return colors:match("\n%s*" .. name .. pattern)
    or (PALETTE[name] and colors:match("\n%s*" .. PALETTE[name] .. pattern))
    or (SLOT_NAME[name] and colors:match("\n%s*" .. SLOT_NAME[name] .. pattern))
end

-- The theme's own border colours, as "rrggbb" and alpha (0-255), read before
-- this changes them (a reload sets them afresh first).
local function theme_border(option)
  local g = hl.get_config(option)
  local c = g and g.colors and g.colors[1]
  if type(c) == "number" then
    c = string.format("0x%08X", c)
  end
  local alpha, rgb = tostring(c):match("^0[xX](%x%x)(%x%x%x%x%x%x)$")
  if rgb then
    return rgb, tonumber(alpha, 16)
  end
end
local theme_active = { theme_border("general:col.active_border") }
-- The whole of a theme's border when it's a gradient (Labra's: pink along the
-- top, green down the sides), as Omarchy's menus draw it: windows that take
-- the theme's border get all of it, not only its first colour.
local function theme_gradient(option)
  local g = hl.get_config(option)
  if type(g) ~= "table" or type(g.colors) ~= "table" or #g.colors < 2 then
    return nil
  end
  local colors = {}
  for _, c in ipairs(g.colors) do
    if type(c) == "number" then
      c = string.format("0x%08X", c)
    end
    local alpha, rgb = tostring(c):match("^0[xX](%x%x)(%x%x%x%x%x%x)$")
    if rgb == nil then
      return nil
    end
    colors[#colors + 1] = string.format("rgba(%s%s)", rgb, alpha)
  end
  return { colors = colors, angle = math.floor((tonumber(g.angle) or 0) + 0.5) }
end
local theme_active_gradient = theme_gradient("general:col.active_border")
-- The same as one window's border (set_prop takes a gradient as text, but
-- drops its first colour: so that one is given twice).
local function gradient_prop(g)
  return g and (g.colors[1] .. " " .. table.concat(g.colors, " ") .. " " .. g.angle .. "deg") or nil
end
local theme_inactive = { theme_border("general:col.inactive_border") }
-- Omarchy's own width and rounding, likewise, for an option set and then
-- taken out again.
local omarchy_border_size = tonumber(hl.get_config("general:border_size")) or 2
local omarchy_rounding = tonumber(hl.get_config("decoration:rounding")) or 0
local function gap_of(option, fallback)
  local g = hl.get_config(option)
  if type(g) == "table" then
    return tonumber(g.top) or fallback
  end
  return tonumber(g) or fallback
end
local omarchy_gaps = gap_of("general:gaps_in", 5)
local omarchy_gaps_out = gap_of("general:gaps_out", 10)
-- Omarchy's no-gaps toggle (SUPER + SHIFT + BACKSPACE) sets every gap to 0 and
-- reloads; while it's on, the gaps are left to it.
local function no_gaps_toggled()
  local f = io.open(state_home .. "/omarchy/toggles/hypr/window-no-gaps.lua", "r")
  if f then
    f:close()
    return true
  end
  return false
end
-- The gap to the screen's edges tiled windows have: the one set here (Tiled,
-- or All windows), else Omarchy's.
local function edge_gap()
  if no_gaps_toggled() then
    return omarchy_gaps_out
  end
  return math.floor(value("tiled", "gaps_out") or omarchy_gaps_out)
end

-- Another theme's colors.toml, as text (yours before Omarchy's).
local omarchy_path = os.getenv("OMARCHY_PATH") or "/usr/share/omarchy"
local function theme_colors_of(name)
  for _, root in ipairs({ home .. "/.config/omarchy/themes/", omarchy_path .. "/themes/" }) do
    local f = io.open(root .. name .. "/colors.toml", "r")
    if f then
      local text = "\n" .. f:read("a")
      f:close()
      return text
    end
  end
end

-- Another theme's hyprland.conf, as text, where it has one: many set their
-- border colours there rather than in colors.toml.
local function theme_conf_of(name)
  for _, root in ipairs({ home .. "/.config/omarchy/themes/", omarchy_path .. "/themes/" }) do
    if io.open(root .. name .. "/colors.toml", "r") then
      local f = io.open(root .. name .. "/hyprland.conf", "r")
      if f == nil then
        return nil
      end
      local text = "\n" .. f:read("a")
      f:close()
      return text
    end
  end
end

-- The first colour of a border option in a theme's hyprland.conf, through a
-- $variable if it names one: "rrggbb" and alpha (0-255).
local function conf_border(conf, option)
  local spec = conf and conf:match("\n[ \t]*col%." .. option .. "[ \t]*=[ \t]*([^\n#]+)")
  local var = spec and spec:match("^%$([%w_]+)")
  if var then
    spec = conf:match("\n[ \t]*%$" .. var .. "[ \t]*=[ \t]*([^\n#]+)")
  end
  if spec == nil then
    return nil
  end
  local rgb, alpha = spec:match("rgba%((%x%x%x%x%x%x)(%x%x)%)")
  if rgb == nil then
    rgb = spec:match("rgb%((%x%x%x%x%x%x)%)")
    alpha = "ff"
  end
  if rgb == nil then
    alpha, rgb = spec:match("0[xX](%x%x)(%x%x%x%x%x%x)")
  end
  if rgb then
    return rgb, tonumber(alpha, 16)
  end
end

-- A theme's own border colours: those its hyprland.conf sets, else (as
-- Omarchy makes them from its colors.toml) its hyprland_active_border (the
-- first colour of it), else its accent; and its hyprland_inactive_border,
-- else Omarchy's grey.
local function own_border(colors, conf)
  local function first(key)
    local spec = colors:match("\n%s*" .. key .. '%s*=%s*"([^"]*)"')
    if spec == nil then
      return nil
    end
    local rgb, alpha = spec:match("rgba?%((%x%x%x%x%x%x)(%x?%x?)%)")
    if rgb then
      return rgb, alpha ~= "" and tonumber(alpha, 16) or 255
    end
  end
  local a = { conf_border(conf, "active_border") }
  if a[1] == nil then
    a = { first("hyprland_active_border") }
  end
  if a[1] == nil then
    a = { colors:match('\n%s*accent%s*=%s*"#?(%x%x%x%x%x%x)"'), 255 }
  end
  local i = { conf_border(conf, "inactive_border") }
  if i[1] == nil then
    i = { first("hyprland_inactive_border") }
  end
  if i[1] == nil then
    i = { "595959", 170 }
  end
  return a, i
end

-- The colours a kind takes: its theme's (a sidebar's own theme, from the
-- Sidebar plugin, comes as `colors`), and that theme's own border colours.
local function kind_colors(kind, colors)
  local name = value(kind, "theme")
  if colors == nil and name and name ~= "current" then
    colors = theme_colors_of(name)
  end
  if colors == nil then
    return theme_colors, theme_active, theme_inactive
  end
  local a, i = own_border(colors, name and name ~= "current" and theme_conf_of(name) or nil)
  return colors, a, i
end

-- A kind's border colours as Hyprland takes them: "rgba(rrggbbaa)", focused and
-- unfocused; nil for one left as it is.
local missing = {} -- colour names already reported
local function border_colours(kind, given)
  local colors, own_active, own_inactive = kind_colors(kind, given)
  -- "theme's border" (unset, or chosen by name): the border of the theme in
  -- use, with or without an opacity (a sidebar with a theme of its own keeps
  -- that one's). Named colours (accent, palette...) are the tab's theme's.
  local function one(name, opacity, theme, current)
    if name == nil and opacity == nil then
      return nil
    end
    if (name == nil or name == "theme") and given == nil and current[1] then
      theme = current
    end
    local rgb, alpha = theme[1], theme[2]
    if name ~= nil and name ~= "theme" then -- (else the theme's border, above)
      rgb = colour_in(colors, name)
      alpha = 255
      if rgb == nil then
        if not missing[name] then
          missing[name] = true
          notify("No colour \"" .. name .. "\" in the theme; that border keeps the theme's")
        end
        rgb, alpha = theme[1], theme[2]
      end
    end
    if rgb == nil then
      return nil
    end
    if opacity ~= nil then
      alpha = math.floor(math.max(0, math.min(1, opacity)) * 255 + 0.5)
    end
    return string.format("rgba(%s%02x)", rgb, alpha)
  end
  local active = one(value(kind, "border_colour"), value(kind, "border_opacity"), own_active, theme_active)
  -- A gradient: the first colour (as above; the theme's when unset), then
  -- border_colour_2 and _3, at the same opacity.
  local gradient
  local second, third = value(kind, "border_colour_2"), value(kind, "border_colour_3")
  local function extra(name)
    return name ~= nil and name ~= "none"
  end
  -- Either extra colour makes it a gradient (the third alone too).
  if extra(second) or extra(third) then
    local first = active or one(nil, value(kind, "border_opacity") or (theme_active[2] or 255) / 255, own_active, theme_active)
    local alpha = first and first:match("^rgba%(%x%x%x%x%x%x(%x%x)%)$")
    local list = { first }
    for n, name in ipairs({ second or "none", third or "none" }) do
      if extra(name) then
        -- "theme": the theme's own border colour.
        local rgb = name == "theme" and ((given == nil and theme_active[1]) or own_active[1]) or colour_in(colors, name)
        local own = value(kind, "border_opacity_" .. (n + 1))
        local a = own and string.format("%02x", math.floor(math.max(0, math.min(1, own)) * 255 + 0.5)) or alpha or "ff"
        if rgb then
          list[#list + 1] = "rgba(" .. rgb .. a .. ")"
        end
      end
    end
    if first and #list > 1 then
      gradient = { colors = list, angle = math.floor((value(kind, "border_angle") or 45) + 0.5) % 360 }
    end
  end
  -- The theme's own border with only an opacity set: all of a gradient
  -- (Harbordark's, Labra's) at that opacity, as Omarchy's menus draw it, not
  -- only its first colour.
  local name = value(kind, "border_colour")
  local opacity = value(kind, "border_opacity")
  if gradient == nil and (name == nil or name == "theme") and opacity ~= nil and given == nil and theme_active_gradient then
    local alpha = string.format("%02x", math.floor(math.max(0, math.min(1, opacity)) * 255 + 0.5))
    local list = {}
    for _, c in ipairs(theme_active_gradient.colors) do
      list[#list + 1] = (c:gsub("^rgba%((%x%x%x%x%x%x)%x%x%)$", "rgba(%1" .. alpha .. ")"))
    end
    gradient = { colors = list, angle = theme_active_gradient.angle }
  end
  return active,
    one(value(kind, "border_colour_unfocused"), value(kind, "border_opacity_unfocused"), own_inactive, theme_inactive),
    gradient
end
-- A gradient as a rule takes it (its colours, then the angle).
local function gradient_text(g)
  return g and (table.concat(g.colors, " ") .. " " .. g.angle .. "deg") or nil
end

local function border_width(kind)
  if value(kind, "border") == false then
    return 0
  end
  return value(kind, "border_size")
end

-- Applying ----------------------------------------------------------------------
--
-- Everything is applied by `apply`, again after every change from the settings
-- panel: Hyprland's settings for tiled windows, named rules (made again under
-- the same name, which replaces them at once, or turned off), the rounding of
-- each floating window, the shadow switch, and sidebars and pinned windows
-- through their plugins.

-- A named rule made again replaces the one before, but keeps any match field
-- the new one doesn't give: so a rule is turned off with its own match (one
-- turned off by matching nothing could never match again), and on explicitly.
local function rule(name, spec)
  spec.name = name
  spec.enabled = true
  hl.window_rule(spec)
end
local function no_rule(name, match)
  hl.window_rule({ name = name, enabled = false, match = match })
end

-- Older Omarchy made windows slightly see-through with a rule on the windows
-- tagged "default-opacity" (apps that should stay solid drop the tag): there
-- this does the same, for the same windows. Omarchy 4.5 dropped that tag (only
-- a few apps opt in to see-through, tagged "transparent-window"), so there it
-- reaches every window, as the panel's "All windows" says.
local OMARCHY_OPACITY_TAG = (function()
  local f = io.open("/usr/share/omarchy/default/hypr/windows.lua")
  local source = f and f:read("a") or ""
  if f then
    f:close()
  end
  return source:find("default-opacity", 1, true) and "default-opacity" or nil
end)()
local SOLID_VIDEO = "(^.+-youtube\\.com__.*$|^.+-app\\.zoom\\.us__wc_home.*$)"
local function opacity_match(match)
  match.tag = OMARCHY_OPACITY_TAG
  return match
end

local function opacity_of(kind)
  -- Solid text: no window fades; terminals' backgrounds do it instead.
  if config.glass_text_solid then
    return "1.000 1.000"
  end
  local a, i = value(kind, "opacity"), value(kind, "opacity_unfocused")
  if a == nil and i == nil then
    return nil
  end
  a = a or 1
  i = i or a
  return string.format("%.3f %.3f", math.max(0.1, math.min(1, a)), math.max(0.1, math.min(1, i)))
end

-- What floating windows change from tiled ones.
local function differs(option)
  return value("floating", option) ~= value("tiled", option)
end

-- Rounding: a rule can't go past 20, and Omarchy's popped-out windows (SUPER +
-- O) have a rule of their own. So each floating window gets it set, and loses
-- it again once tiled. Sidebars are the Sidebar plugin's.
local rounded = {} -- address -> true: set here
local function is_sidebar(window)
  local ws = window.workspace and window.workspace.name or ""
  return ws:match("^special:sidebar%d*$") ~= nil
end
local function is_popped(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == "pop" then
      return true
    end
  end
  return false
end
-- Border colours: a window the Sidebar or Dock plugin let go of keeps the
-- colours they set on it, which beat any rule (and "unset" leaves it with
-- none). So a popped-out window gets its colours set on it here, and keeps
-- getting its kind's (floating or tiled) once back in, as they change; so do
-- the windows those plugins let go of (`adopt`). Sidebars and docked windows
-- are their plugins'. The colours outlast a reload (a theme change reloads),
-- so the windows are remembered in a file, and so are the ones the plugins
-- listed before this took them over.
local framed = {} -- address -> true: colours set here
local framed_file = state_home .. "/omarchy-window-style/framed"
local function save_framed()
  os.execute("mkdir -p " .. quote(state_home .. "/omarchy-window-style"))
  local f = io.open(framed_file, "w")
  if f then
    for address in pairs(framed) do
      f:write(address, "\n")
    end
    f:close()
  end
end
do
  local pruned = false
  for _, file in ipairs({ framed_file, state_home .. "/omarchy-dock/restored-borders",
      state_home .. "/omarchy-sidebar/restored-borders" }) do
    local f = io.open(file, "r")
    if f then
      for address in f:lines() do
        if hl.get_window("address:" .. address) then
          framed[address] = true
        else
          pruned = true
        end
      end
      f:close()
    end
  end
  if pruned then
    save_framed()
  end
end
local function rgba_of(t)
  return t[1] and string.format("rgba(%s%02x)", t[1], t[2] or 255) or nil
end
local function frame(window)
  local popped = is_popped(window)
  if not popped and (not framed[window.address] or window.pinned) then
    return
  end
  local kind = popped and "popped" or (window.floating and "floating" or "tiled")
  local a, i, g = border_colours(kind)
  local ta, ti, tg = border_colours("tiled")
  -- Its kind's gradient or colour, else tiled windows', else the theme's,
  -- gradient and all ("unset" would leave the window an empty border).
  a = gradient_prop(g) or a or gradient_prop(tg) or ta or gradient_prop(theme_active_gradient) or rgba_of(theme_active)
  i = i or ti or rgba_of(theme_inactive)
  local selector = "address:" .. window.address
  if a then
    hl.dispatch(hl.dsp.window.set_prop({ prop = "active_border_color", value = a, window = selector }))
  end
  if i then
    hl.dispatch(hl.dsp.window.set_prop({ prop = "inactive_border_color", value = i, window = selector }))
  end
  if not framed[window.address] then
    framed[window.address] = true
    save_framed()
  end
end

-- A window the Sidebar or Dock plugin lets go of: its kind's colours from now on.
local function adopt(window)
  window = window and window.address and hl.get_window("address:" .. window.address)
  if window == nil then
    return
  end
  framed[window.address] = true
  frame(window)
  save_framed()
end

local function round(window)
  if window == nil or is_sidebar(window) then
    return
  end
  frame(window)
  local r = value(is_popped(window) and "popped" or "floating", "rounding")
  local selector = "address:" .. window.address
  if window.floating and r then
    hl.dispatch(hl.dsp.window.set_prop({ prop = "rounding", value = tostring(math.floor(r)), window = selector }))
    rounded[window.address] = true
  elseif rounded[window.address] then
    hl.dispatch(hl.dsp.window.set_prop({ prop = "rounding", value = "unset", window = selector }))
    rounded[window.address] = nil
  end
end
hl.on("window.update_rules", guard("rounding a floating window", round))

-- Opacity set on the window itself, which beats every rule whatever its order
-- (rules alone lost to Omarchy's Glassy rule for every window now and then, and
-- a focused browser went see-through). Browsers are always solid; with "Keep
-- text solid" every window is. A window once set this way keeps being set (a
-- property can't be unset): its kind's opacity, or solid.
local propped = {} -- address -> "focused unfocused" as set
local function is_browser(window)
  for _, tag in ipairs(window.tags or {}) do
    local t = tag:gsub("%*$", "")
    if t == "chromium-based-browser" or t == "firefox-based-browser" then
      return true
    end
  end
  return false
end
local function opacity_props(window)
  if window == nil or window.address == nil then
    return
  end
  local solid = config.glass_text_solid or is_browser(window)
  if not solid and not propped[window.address] then
    return
  end
  local a, i = "1", "1"
  if not solid then
    local o = opacity_of(window.floating and "floating" or "tiled")
    if o then
      a, i = o:match("^(%S+) (%S+)$")
    end
  end
  local key = a .. " " .. i
  if propped[window.address] == key then
    return
  end
  propped[window.address] = key
  local selector = "address:" .. window.address
  hl.dispatch(hl.dsp.window.set_prop({ prop = "opacity", value = a, window = selector }))
  hl.dispatch(hl.dsp.window.set_prop({ prop = "opacity_inactive", value = i, window = selector }))
end
hl.on("window.update_rules", guard("setting a window's opacity", opacity_props))
hl.on("window.open", guard("setting a window's opacity", function(window)
  local address = window and window.address
  -- Its tags (a browser's) come with its rules, just after it opens.
  hl.timer(function()
    opacity_props(address and hl.get_window("address:" .. address))
  end, { timeout = 150, type = "oneshot" })
end))
hl.on("window.close", function(window)
  if window and window.address then
    rounded[window.address] = nil
    propped[window.address] = nil
    if framed[window.address] then
      framed[window.address] = nil
      save_framed()
    end
  end
end)

local write_menus -- defined with the menus, below
local shell_rounding -- the rounding the shell was last told of

-- The shadow switch and look (Hyprland's one for every window). On its own,
-- for the global shadow settings: their arrows change it many times a second.
-- New windows floating: a rule every window matches (floating is taken as a
-- window opens, so the ones open already stay as they are).
local function apply_open_as()
  if config.open_as == "floating" then
    rule("window-style-open-floating", { match = { class = ".*" }, float = true })
  else
    no_rule("window-style-open-floating", { class = ".*" })
  end
end

-- The Agent Sidebar plugin's windows: they open as its own open_as says.
local function agent_mode(window)
  if type(agent_sidebar) ~= "table" or type(agent_sidebar.open_as) ~= "function" then
    return nil
  end
  local mine
  if type(agent_sidebar.is_agent) == "function" then
    mine = agent_sidebar.is_agent(window)
  else
    local class = window.class or ""
    mine = class == "org.omarchy.agent" or class:sub(1, 18) == "org.omarchy.agent."
      or class:match("^sidebar%.agent%.s") ~= nil
  end
  return mine and agent_sidebar.open_as() or nil
end

-- On a floating workspace Omarchy gives floating windows a titlebar (its
-- hyprbars plugin, not on pinned ones here), drawn above the window. A window
-- placed just under the bar while it had none (popped out, docked) gets it back
-- once unpinned, over the bar: so it's moved down until the titlebar clears it.
local function titlebar_height(w)
  if w.pinned or not w.floating then
    return 0
  end
  local on = false
  for _, tag in ipairs(w.tags or {}) do
    if tag:gsub("%*$", "") == "omarchy-floating-workspace" then
      on = true
    end
  end
  if not on then
    return 0
  end
  local ok, h = pcall(hl.get_config, "plugin:hyprbars:bar_height")
  return (ok and tonumber(h)) or 0
end

local function clear_bar(w)
  local bar = titlebar_height(w)
  local m = w.monitor
  if bar <= 0 or m == nil or w.at == nil or (w.fullscreen or 0) ~= 0 then
    return
  end
  local r = m.reserved or {}
  -- The titlebar's top where a tiled window's would be: the outer gap below
  -- the bar (as floating workspaces keep the tiled gaps).
  local top = m.y + (r.top or 0) + edge_gap() + bar
  if w.at.y < top then
    hl.dispatch(hl.dsp.window.move({ x = w.at.x, y = top, window = "address:" .. w.address }))
  end
end

-- A floating window bigger than its screen's visible area (the screen less the
-- bar and other reserved edges, Omarchy's outer gap and the border) is shrunk
-- to fit and centred. Apps that remember their size from a bigger or unscaled
-- screen (Chrome) otherwise open running off the edge. Sidebars, docked and
-- pinned windows and fullscreen ones are their own business.
local function fit_to_screen(address)
  local w = hl.get_window(address)
  if w == nil or not w.floating or w.pinned or is_sidebar(w) or w.size == nil then
    return
  end
  -- (fullscreen is a mode number: 0, not false, when it isn't.)
  if w.fullscreen ~= nil and w.fullscreen ~= false and w.fullscreen ~= 0 then
    return
  end
  local m = w.monitor
  if m == nil or (m.width or 0) <= 0 or (m.height or 0) <= 0 or not m.scale or m.scale <= 0 then
    return
  end
  local r = m.reserved or {}
  local edge = edge_gap()
  local border = border_width("floating") or omarchy_border_size
  local bar = titlebar_height(w)
  local max_w = math.floor(m.width / m.scale - (r.left or 0) - (r.right or 0) - 2 * (edge + border))
  local max_h = math.floor(m.height / m.scale - (r.top or 0) - (r.bottom or 0) - 2 * (edge + border) - bar)
  if max_w <= 0 or max_h <= 0 or (w.size.x <= max_w and w.size.y <= max_h) then
    clear_bar(w)
    return
  end
  hl.dispatch(hl.dsp.window.resize({ x = math.min(w.size.x, max_w), y = math.min(w.size.y, max_h), window = address }))
  hl.dispatch(hl.dsp.window.center({ window = address }))
  hl.timer(guard("keeping a titlebar under the bar", function()
    local again = hl.get_window(address)
    if again then
      clear_bar(again)
    end
  end), { timeout = 50, type = "oneshot" })
end

-- Checked as it opens and again a moment later: some apps (Chrome) only set
-- their remembered size after the window is shown.
local function fit_soon(address)
  fit_to_screen(address)
  hl.timer(guard("fitting a new window to the screen", function()
    fit_to_screen(address)
  end), { timeout = 300, type = "oneshot" })
end

-- A workspace turned floating (Super + L): Omarchy frees each window where it
-- was tiled but draws it 10 px in on every side (IN_PLACE_INSET in
-- default/hypr/workspace-modes.lua), so floating windows sit 20 px further
-- apart than tiled ones. Their tiled spots are noted first; then each window
-- Omarchy would float in place (in view, not filling 80% of the screen both
-- ways: the rest it centres) takes its whole spot back, less its titlebar:
-- the same gaps as tiled. Late enough to follow Omarchy's open rule, which
-- Hyprland applies to open windows too when the mode redefines it.
local LONE_SHARE = 0.8
local function usable_area(m)
  local width, height = math.floor(m.width / m.scale), math.floor(m.height / m.scale)
  if (m.transform or 0) % 2 == 1 then
    width, height = height, width
  end
  local r = m.reserved or {}
  local left, top = r.left or r[1] or 0, r.top or r[2] or 0
  local right, bottom = r.right or r[3] or 0, r.bottom or r[4] or 0
  return { x = (m.x or 0) + left, y = (m.y or 0) + top, width = width - left - right, height = height - top - bottom }
end
local function keep_tiled_gaps(spots)
  local ok, bar = pcall(hl.get_config, "plugin:hyprbars:bar_height")
  bar = (ok and tonumber(bar)) or 0
  for address, spot in pairs(spots) do
    local w = hl.get_window(address)
    local m = w and w.monitor
    if w and w.floating and not w.pinned and (w.fullscreen or 0) == 0 and m and m.width then
      local area = usable_area(m)
      local in_view = spot.x >= area.x and spot.x + spot.width <= area.x + area.width
        and spot.y >= area.y and spot.y + spot.height <= area.y + area.height
      local fills = spot.width > area.width * LONE_SHARE and spot.height > area.height * LONE_SHARE
      if in_view and not fills then
        hl.dispatch(hl.dsp.window.resize({ x = spot.width, y = spot.height - bar, relative = false, window = address }))
        hl.dispatch(hl.dsp.window.move({ x = spot.x, y = spot.y + bar, relative = false, window = address }))
      end
    end
  end
end
if type(o) == "table" and type(o.workspace_mode) == "function" and not o.window_style_gaps then
  local workspace_mode = o.workspace_mode
  o.workspace_mode = function(spec)
    local spots
    if type(spec) == "table" and spec.mode == "floating" and spec.workspace ~= nil then
      spots = {}
      for _, w in ipairs(hl.get_workspace_windows(tostring(spec.workspace)) or {}) do
        if not w.floating and (w.fullscreen or 0) == 0 and w.at and w.size then
          spots["address:" .. w.address] = { x = w.at.x, y = w.at.y, width = w.size.x, height = w.size.y }
        end
      end
    end
    local r = workspace_mode(spec)
    if spots and next(spots) then
      -- Once Omarchy's moves have landed.
      hl.timer(guard("keeping the tiled gaps", function()
        keep_tiled_gaps(spots)
      end), { timeout = 200, type = "oneshot" })
    end
    return r
  end
  o.window_style_gaps = true
end

-- Every floating window with a titlebar, fitted and kept under the bar: on
-- each config load, which a new titlebar height (or bar, or gap) brings, so
-- windows placed for a shorter titlebar don't end up with it on the bar.
local function fit_all()
  for _, w in ipairs(hl.get_windows() or {}) do
    -- Ours, not the plugin's: right after a load it still has Omarchy's.
    local bar = titlebar_height(w) > 0 and math.floor(config.titlebar_height + 0.5) or 0
    local m = w.monitor
    if w.floating and bar > 0 and not is_sidebar(w) and (w.fullscreen or 0) == 0 and m and m.scale and w.at and w.size then
      local r = m.reserved or {}
      local top = m.y + (r.top or 0) + edge_gap() + bar
      if w.at.y < top then
        -- Down just enough, where it is across; shorter if that runs it off.
        local bottom = m.y + math.floor(m.height / m.scale) - (r.bottom or 0) - edge_gap()
        local address = "address:" .. w.address
        if top + w.size.y > bottom then
          hl.dispatch(hl.dsp.window.resize({ x = w.size.x, y = math.max(100, bottom - top), relative = false, window = address }))
        end
        hl.dispatch(hl.dsp.window.move({ x = w.at.x, y = top, relative = false, window = address }))
      end
    end
  end
end
hl.timer(guard("keeping titlebars under the bar", fit_all), { timeout = 800, type = "oneshot" })

-- Unpinned (popped back in, undocked): fitted again, titlebar and all, once
-- the pop-out or the Dock has finished with it.
hl.on("window.pin", guard("fitting an unpinned window", function(window)
  if window == nil or window.address == nil then
    return
  end
  local address = "address:" .. window.address
  hl.timer(guard("fitting an unpinned window", function()
    local w = hl.get_window(address)
    if w and not w.pinned and w.floating then
      fit_to_screen(address)
    end
  end), { timeout = 150, type = "oneshot" })
end))

-- A new window, once open. An agent's the floating rule caught but its plugin
-- wants tiled: tiled again. Otherwise, opened tiled on a regular workspace
-- (not a sidebar's or the scratchpad's): floated (when a rule tiled it),
-- popped out or docked, as open_as says. Focused first: both act on the focused window.
hl.on("window.open", guard("opening a new window", function(window)
  if window == nil or window.address == nil then
    return
  end
  local address = "address:" .. window.address
  local agent = agent_mode(window)
  if agent ~= nil then
    if config.open_as == "floating" and window.floating and agent ~= "sidebar" and agent ~= "floating" then
      hl.dispatch(hl.dsp.window.float({ action = "disable", window = address }))
    end
    return
  end
  local mode = config.open_as
  local ws = window.workspace and window.workspace.name or ""
  if window.floating then
    fit_soon(address)
  end
  -- "workspace": Omarchy's workspace modes float or tile it (SUPER + L).
  if mode == "tiled" or mode == "workspace" or window.floating or window.pinned or ws == "" or ws:sub(1, 8) == "special:" then
    return
  end
  -- Floating, but another rule tiled it (Omarchy's browser rule tiles Chrome
  -- and other Chromium browsers): floated here instead, centred.
  if mode == "floating" then
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = address }))
    hl.dispatch(hl.dsp.window.center({ window = address }))
    fit_soon(address)
    return
  end
  hl.timer(guard("opening a new window", function()
    local w = hl.get_window(address)
    if w == nil or w.floating then
      return
    end
    hl.dispatch(hl.dsp.focus({ window = address }))
    hl.timer(guard("opening a new window", function()
      local active = hl.get_active_window()
      if active == nil or active.address ~= window.address or active.floating then
        return
      end
      if mode == "popped" then
        hl.exec_cmd("omarchy-hyprland-window-pop")
      elseif type(dock) == "table" and dock.toggle then
        dock.toggle()
      else
        notify('open_as = "docked" needs the Dock plugin: https://github.com/motorstreak/omarchy-dock')
      end
    end), { timeout = 50, type = "oneshot" })
  end), { timeout = 150, type = "oneshot" })
end))

local function apply_shadow()
  local any = value("tiled", "shadow") == true or value("floating", "shadow") == true
    or value("popped", "shadow") == true or value("scratchpad", "shadow") == true
    or value("sidebars", "shadow") == true
    or value("pinned", "shadow") == true
  if any then
    local alpha = string.format("%02x", math.floor(math.max(0, math.min(1, config.shadow_opacity)) * 255 + 0.5))
    local look
    if config.shadow_look == "glow" then
      local rgb = colour_in(theme_colors, "accent") or theme_active[1] or "000000"
      look = { enabled = true, range = math.floor(config.shadow_size), render_power = 3, offset = { 0, 0 },
        color = "rgba(" .. rgb .. alpha .. ")",
        color_inactive = "rgba(" .. rgb .. (config.shadow_unfocused and alpha or "00") .. ")" }
    else
      look = { enabled = true, range = math.floor(config.shadow_size), render_power = 2, offset = { 0, 0 },
        color = "rgba(000000" .. alpha .. ")",
        color_inactive = "rgba(000000" .. (config.shadow_unfocused and alpha or "00") .. ")" }
    end
    hl.config({ decoration = { shadow = look } })
  else
    hl.config({ decoration = { shadow = { enabled = false } } })
  end
end

-- The scratchpad: Omarchy makes it a drop-down console (default/hypr/
-- qconsole.lua), with a workspace rule taking its windows' borders and the
-- space between them away. Here they're as tiled windows', or the
-- scratchpad's own: the workspace rule given them back (it keeps the rest,
-- the console's size and its first window), and window rules on the
-- workspace for what differs from tiled. Omarchy's rule is made again when
-- the screens change, so this is too, after it.
--
-- Omarchy sizes the console with its bottom gap (the screen below it) and
-- puts it flush against the other edges. Its gaps can only be set all four
-- at once, so the bottom one is worked out as Omarchy does, from the
-- scratchpad's height (the share of the usable screen it covers, from the
-- top), but never closer to the edge than the others, which take the
-- scratchpad's edge gap.
local OMARCHY_HEIGHT = 0.5 -- `share` in Omarchy's default/hypr/qconsole.lua
local SCRATCHPAD = { workspace = "name:special:scratchpad" }
local function scratchpad_workspace()
  local spec = {
    workspace = "special:scratchpad",
    gaps_in = math.floor(value("scratchpad", "gaps") or omarchy_gaps),
    no_border = border_width("scratchpad") == 0,
  }
  -- A screen going away answers nil to everything: Omarchy's edges stay.
  local monitor = hl.get_active_monitor()
  if monitor and monitor.scale and monitor.scale > 0 then
    local reserved = monitor.reserved
    local usable = monitor.height / monitor.scale - reserved.top - reserved.bottom
    local edge = math.floor(value("scratchpad", "gaps_out") or omarchy_gaps_out)
    local height = math.max(0.3, math.min(1, value("scratchpad", "height") or OMARCHY_HEIGHT))
    spec.gaps_out = { top = edge, right = edge, left = edge,
      bottom = math.max(edge, math.floor(usable * (1 - height))) }
  end
  hl.workspace_rule(spec)
end
hl.on("monitor.layout_changed", guard("styling the scratchpad", scratchpad_workspace))
hl.on("monitor.focused", guard("styling the scratchpad", scratchpad_workspace))

-- `active` and `inactive`: tiled windows' colours, which it otherwise has.
local function apply_scratchpad(active, inactive)
  scratchpad_workspace()
  local function differs_scratchpad(option)
    return value("scratchpad", option) ~= value("tiled", option)
  end
  local spec = {}
  if differs_scratchpad("border") or differs_scratchpad("border_size") then
    spec.border_size = math.floor(border_width("scratchpad") or omarchy_border_size)
  end
  if differs_scratchpad("theme") or differs_scratchpad("border_colour") or differs_scratchpad("border_colour_unfocused")
      or differs_scratchpad("border_colour_2") or differs_scratchpad("border_colour_3") or differs_scratchpad("border_angle")
      or differs_scratchpad("border_opacity_2") or differs_scratchpad("border_opacity_3")
      or differs_scratchpad("border_opacity") or differs_scratchpad("border_opacity_unfocused") then
    local a, i, g = border_colours("scratchpad")
    a = gradient_text(g) or a or active
    i = i or inactive
    if a then
      spec.border_color = a .. " " .. (i or a)
    end
  end
  if next(spec) then
    spec.match = SCRATCHPAD
    rule("window-style-scratchpad", spec)
  else
    no_rule("window-style-scratchpad", SCRATCHPAD)
  end
  local opacity = opacity_of("scratchpad")
  local scratch_match = opacity_match({ workspace = SCRATCHPAD.workspace })
  if opacity and (differs_scratchpad("opacity") or differs_scratchpad("opacity_unfocused")) then
    rule("window-style-scratchpad-opacity", { match = scratch_match, opacity = opacity })
  else
    no_rule("window-style-scratchpad-opacity", scratch_match)
  end
end

-- Pinned windows (docked, popped out with SUPER + O) have no titlebar. On a
-- floating workspace Omarchy gives every window one (its hyprbars plugin), drawn
-- above the window, so a window placed just under the bar had its titlebar
-- over the bar. Their plugins place them and their own looks set them apart.
-- Without hyprbars loaded (as on a machine without it) Hyprland rejects the
-- field and fails the whole load, even inside pcall: so only when it's there.
-- A titlebar the title can be read on. Omarchy colours it with the theme's
-- lighter_background, or its selection colour when the theme has none; some
-- themes' selection is pale (Catppuccin Mocha's rosewater), and the title is the
-- light foreground, so it couldn't be read. Omarchy's choice stays where the
-- title reads on it (contrast 4.5:1); otherwise the theme's own raised colours
-- are tried, then a shade of its background mixed toward the text.
local function luminance(hex)
  local function channel(i)
    local c = tonumber(hex:sub(i, i + 1), 16) / 255
    return c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4
  end
  return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5)
end
local function contrast(a, b)
  local la, lb = luminance(a), luminance(b)
  if la < lb then
    la, lb = lb, la
  end
  return (la + 0.05) / (lb + 0.05)
end
local function mix(a, b, t)
  local out = ""
  for i = 1, 5, 2 do
    local x, y = tonumber(a:sub(i, i + 1), 16), tonumber(b:sub(i, i + 1), 16)
    out = out .. string.format("%02x", math.floor(x + (y - x) * t + 0.5))
  end
  return out
end
local function titlebar_colour()
  local bg = colour_in(theme_colors, "background")
  local fg = colour_in(theme_colors, "foreground")
  -- Your choice (the theme's background, another of its colours, your own).
  if config.titlebar_colour ~= "" then
    local own = config.titlebar_colour == "theme" and theme_active[1] or colour_in(theme_colors, config.titlebar_colour)
    if own then
      return own
    end
  end
  if bg == nil or fg == nil then
    return nil
  end
  local omarchy = colour_in(theme_colors, "lighter_background")
  if omarchy == nil or omarchy:lower() == bg:lower() then
    omarchy = colour_in(theme_colors, "selection") or bg
  end
  -- Omarchy's choice wherever the title reads on it: only unreadable ones change.
  if contrast(omarchy, fg) >= 4.5 then
    return omarchy
  end
  -- By name: a list of lookups would end at the first missing one (ipairs).
  for _, name in ipairs({ "lighter_background", "color8" }) do
    local c = colour_in(theme_colors, name)
    if c and c:lower() ~= bg:lower() and contrast(c, fg) >= 4.5 then
      return c
    end
  end
  for _, t in ipairs({ 0.12, 0.08, 0.04 }) do
    local c = mix(bg, fg, t)
    if contrast(c, fg) >= 4.5 then
      return c
    end
  end
  return bg
end

-- Browsers' tab strip colours read off the screen, by theme name (saved, so
-- a theme's colour is known at once the next time it's used).
local browser_file = state_home .. "/omarchy-window-style/browser-colours"
local browser_sampled = {}
do
  local f = io.open(browser_file, "r")
  if f then
    for line in f:lines() do
      local name, hex = line:match("^(%S+)%s+(%x%x%x%x%x%x)$")
      if name then
        browser_sampled[name] = hex:lower()
      end
    end
    f:close()
  end
end
-- The titlebars' opacity: its own, or the windows'.
local function titlebar_alpha()
  local a = config.titlebar_opacity
  if type(a) ~= "number" or a < 0 then
    a = value("floating", "opacity") or 1
  end
  return math.max(0, math.min(1, a))
end
-- "rrggbb" as Hyprbars' colour, at the titlebars' opacity.
-- A light theme (as omarchy-theme-color decides: colors.toml's mode, a
-- light.mode marker, or else a light background): its frost is brighter.
local function light_theme()
  local mode = theme_colors:match('\n%s*mode%s*=%s*"(%a+)"')
  if mode then
    return mode == "light"
  end
  local f = io.open(state_home .. "/omarchy/current/theme/light.mode", "r")
  if f then
    f:close()
    return true
  end
  local bg = colour_in(theme_colors, "background")
  return bg ~= nil and luminance(bg) > 0.5
end

-- How much of what's behind see-through glass (terminals, titlebars) a
-- layer under it hides: white in a light theme, black in a dark one.
local MILK = 0.6
-- `a` of colour `hex` over that layer, as one colour and alpha.
local function over_backing(hex, a)
  local alpha = a + (1 - a) * MILK
  return mix(hex, light_theme() and "ffffff" or "000000", (1 - a) * MILK / alpha), alpha
end

local function bar_rgba(hex)
  local a = titlebar_alpha()
  if a >= 0.999 then
    return "rgb(" .. hex .. ")"
  end
  hex, a = over_backing(hex, a)
  return string.format("rgba(%s%02x)", hex, math.floor(a * 255 + 0.5))
end

local function current_theme_name()
  local f = io.open(state_home .. "/omarchy/current/theme.name", "r")
  local name = f and (f:read("l") or "") or ""
  if f then
    f:close()
  end
  return name
end

local function apply_titlebars()
  local ok, h = pcall(hl.get_config, "plugin:hyprbars:bar_height")
  if not ok or h == nil then
    return
  end
  -- Browsers: their tab strip's colour, with a title that reads on it. The
  -- colour Chromium draws is its own shade of the theme's seed
  -- (chromium.theme), so it's read off a browser's tab strip once focused
  -- (browser_sampled, per theme); the seed until then.
  local browser
  if config.titlebar_browser then
    browser = browser_sampled[current_theme_name()]
    if browser == nil then
      local f = io.open(state_home .. "/omarchy/current/theme/chromium.theme", "r")
      local text = f and f:read("a") or ""
      if f then
        f:close()
      end
      local r, g, b = text:match("(%d+)%s*,%s*(%d+)%s*,%s*(%d+)")
      if r then
        browser = string.format("%02x%02x%02x", tonumber(r), tonumber(g), tonumber(b))
      end
    end
  end
  local browser_match = { tag = "chromium-based-browser" }
  if browser then
    local light = contrast(browser, "000000") > contrast(browser, "ffffff")
    pcall(rule, "window-style-browser-titlebar", { match = browser_match,
      ["hyprbars:bar_color"] = bar_rgba(browser),
      ["hyprbars:title_color"] = light and "rgb(1a1a1a)" or "rgb(f0f0f0)" })
  else
    pcall(no_rule, "window-style-browser-titlebar", browser_match)
  end
  pcall(rule, "window-style-pinned-no-titlebar", { match = { pin = true }, ["hyprbars:no_bar"] = true })
  hl.timer(guard("keeping titlebars under the bar", fit_all), { timeout = 300, type = "oneshot" })
  -- See-through bars blur what's behind them, as glass windows do.
  pcall(hl.config, { plugin = { hyprbars = { bar_blur = titlebar_alpha() < 0.999 } } })
  -- The buttons' hover background (and coloured buttons) rounded like the
  -- window's corner, sharing its centre: the corner's radius less the button's
  -- inset from the bar's top (Omarchy's are square; traffic lights stay round,
  -- and the plugin caps it at a circle).
  if not TITLEBAR_LIGHTS[config.titlebar_buttons] then
    local ok_h, h = pcall(hl.get_config, "plugin:hyprbars:bar_height")
    local ok_s, size = pcall(hl.get_config, "plugin:hyprbars:bar_button_size")
    h = (ok_h and tonumber(h)) or config.titlebar_height
    size = (ok_s and tonumber(size)) or config.titlebar_button_size
    local r = value("floating", "rounding") or omarchy_rounding
    pcall(hl.config, { plugin = { hyprbars = { button_rounding = math.max(0, math.floor(r - (h - size) / 2 + 0.5)) } } })
  end
  local bar = titlebar_colour()
  if bar then
    -- Unfocused buttons: clear (they show each window's own bar colour, a
    -- browser's too), but traffic lights stay as grey circles.
    pcall(hl.config, { plugin = { hyprbars = { bar_color = bar_rgba(bar),
      inactive_button_color = TITLEBAR_LIGHTS[config.titlebar_buttons] and "rgba(80808059)" or "rgba(00000000)" } } })
  end
end
WINDOW_STYLE_RECOLOUR = function()
  -- After Omarchy's own add_button calls (its colours set just before).
  hl.timer(guard("colouring the titlebars", apply_titlebars), { timeout = 50, type = "oneshot" })
end

-- A browser's tab strip colour, as the sampler read it ("rrggbb"): kept for
-- this theme and its titlebars recoloured if it changed.
local function browser_colour(hex)
  hex = tostring(hex or ""):lower():match("^#?(%x%x%x%x%x%x)$")
  local name = current_theme_name()
  if hex == nil or name == "" or browser_sampled[name] == hex then
    return
  end
  browser_sampled[name] = hex
  local lines = {}
  for n, h in pairs(browser_sampled) do
    lines[#lines + 1] = n .. " " .. h
  end
  table.sort(lines)
  local f = io.open(browser_file, "w")
  if f then
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
  end
  apply_titlebars()
end

-- Read off the screen once a browser is focused (raised, so on top): one
-- pixel near the right end of its tab strip, just below the titlebar.
local last_sample = 0
hl.on("window.active", guard("matching a browser's titlebar", function(window)
  if not config.titlebar_browser or window == nil then
    return
  end
  local browser = false
  for _, tag in ipairs(window.tags or {}) do
    browser = browser or tag:gsub("%*$", "") == "chromium-based-browser"
  end
  local now = os.time()
  if not browser or now - last_sample < 10 then
    return
  end
  last_sample = now
  local address = window.address
  hl.timer(guard("matching a browser's titlebar", function()
    local w = hl.get_window("address:" .. address)
    local active = hl.get_active_window()
    if w == nil or active == nil or active.address ~= address or w.fullscreen and w.fullscreen ~= 0 then
      return
    end
    local x, y = math.floor(w.at.x + w.size.x - 20), math.floor(w.at.y + 4)
    hl.exec_cmd("sh -c " .. quote("c=$(grim -g '" .. x .. "," .. y .. " 1x1' - 2>/dev/null | magick - -format '%[hex:p{0,0}]' info: 2>/dev/null)"
      .. " && [ -n \"$c\" ] && hyprctl eval \"window_style.browser_colour('$c')\" >/dev/null"))
  end), { timeout = 500, type = "oneshot" })
end))

local function apply()
  apply_open_as()
  apply_titlebars()
  -- Tiled: Hyprland's own settings, Omarchy's where nothing is set.
  local width = border_width("tiled")
  local active, inactive, active_gradient = border_colours("tiled")
  local function theme_rgba(t)
    return t[1] and string.format("rgba(%s%02x)", t[1], t[2] or 255) or nil
  end
  hl.config({ general = {
    border_size = math.floor(width or omarchy_border_size),
    col = { active_border = active_gradient or active or theme_active_gradient or theme_rgba(theme_active), inactive_border = inactive or theme_rgba(theme_inactive) },
  } })
  local rounding = math.floor(value("tiled", "rounding") or omarchy_rounding)
  hl.config({ decoration = { rounding = rounding } })
  -- Gaps: between tiled windows and to the screen's edges, Omarchy's where
  -- nothing is set (the scratchpad takes these too unless it sets its own).
  if not no_gaps_toggled() then
    hl.config({ general = {
      gaps_in = math.floor(value("tiled", "gaps") or omarchy_gaps),
      gaps_out = edge_gap(),
    } })
  end
  -- The shell's menus and panels round as Hyprland does, but it reads that
  -- only on a theme change: tell it.
  if rounding ~= shell_rounding then
    shell_rounding = rounding
    hl.exec_cmd("omarchy-shell -q window-style-panel restyle")
  end
  local o_tiled = opacity_of("tiled")
  if o_tiled then
    rule("window-style-tiled-opacity", { match = opacity_match({ float = false }), opacity = o_tiled })
  else
    no_rule("window-style-tiled-opacity", opacity_match({ float = false }))
  end

  -- Floating: a rule for what differs from tiled.
  local spec = {}
  if differs("border") or differs("border_size") then
    local w = border_width("floating")
    spec.border_size = math.floor(w or omarchy_border_size)
  end
  if differs("border_colour") or differs("border_colour_unfocused")
      or differs("border_colour_2") or differs("border_colour_3") or differs("border_angle")
      or differs("border_opacity_2") or differs("border_opacity_3")
      or differs("border_opacity") or differs("border_opacity_unfocused") then
    local a, i, g = border_colours("floating")
    a = gradient_text(g) or a or active or theme_rgba(theme_active)
    i = i or inactive or theme_rgba(theme_inactive)
    if a then
      spec.border_color = a .. " " .. (i or a)
    end
  end
  if next(spec) then
    spec.match = { float = true }
    rule("window-style-floating", spec)
  else
    no_rule("window-style-floating", { float = true })
  end
  -- Always, not only when it differs from tiled: the tiled rule leaves floating
  -- windows (sidebars too) to Omarchy's own opacity rule.
  local o_floating = opacity_of("floating")
  if o_floating then
    rule("window-style-floating-opacity", { match = opacity_match({ float = true }), opacity = o_floating })
  else
    no_rule("window-style-floating-opacity", opacity_match({ float = true }))
  end
  -- Older Omarchy kept video windows (YouTube and Zoom web apps) solid by
  -- dropping their tag; without the tag, a later rule does the same.
  -- Browsers are always solid, focused or not (pages are hard to read
  -- through glass), whatever the opacity of their kind.
  if OMARCHY_OPACITY_TAG == nil then
    for _, browser in ipairs({ "chromium-based-browser", "firefox-based-browser" }) do
      for kind, float in pairs({ tiled = false, floating = true }) do
        local name = "window-style-solid-" .. browser .. "-" .. kind
        rule(name, { match = { tag = browser, float = float }, opacity = "1 1" })
      end
    end
    rule("window-style-solid-video", { match = { class = SOLID_VIDEO }, opacity = "1 1" })
  end

  -- Popped out: rules on Omarchy's "pop" tag for what differs from floating
  -- (made after the floating ones, so they win).
  local function differs_popped(option)
    return value("popped", option) ~= value("floating", option)
  end
  local pspec = {}
  if differs_popped("border") or differs_popped("border_size") then
    local w = border_width("popped")
    pspec.border_size = math.floor(w or omarchy_border_size)
  end
  if differs_popped("border_colour") or differs_popped("border_colour_unfocused")
      or differs_popped("border_colour_2") or differs_popped("border_colour_3") or differs_popped("border_angle")
      or differs_popped("border_opacity_2") or differs_popped("border_opacity_3")
      or differs_popped("border_opacity") or differs_popped("border_opacity_unfocused") then
    local a, i, g = border_colours("popped")
    a = gradient_text(g) or a or active or theme_rgba(theme_active)
    i = i or inactive or theme_rgba(theme_inactive)
    if a then
      pspec.border_color = a .. " " .. (i or a)
    end
  end
  if next(pspec) then
    pspec.match = { tag = "pop" }
    rule("window-style-popped", pspec)
  else
    no_rule("window-style-popped", { tag = "pop" })
  end
  local o_popped = opacity_of("popped")
  if o_popped and (differs_popped("opacity") or differs_popped("opacity_unfocused")) then
    rule("window-style-popped-opacity", { match = { tag = "pop" }, opacity = o_popped })
  else
    no_rule("window-style-popped-opacity", { tag = "pop" })
  end
  guard("styling the scratchpad", apply_scratchpad)(active or theme_rgba(theme_active),
    inactive or theme_rgba(theme_inactive))

  -- A rule made new doesn't reach windows already open (a replaced one does):
  -- the windows popped out now take the tag again, which checks their rules.
  for _, w in ipairs(hl.get_windows()) do
    if is_popped(w) then
      local selector = "address:" .. w.address
      hl.dispatch(hl.dsp.window.tag({ tag = "-pop", window = selector }))
      hl.dispatch(hl.dsp.window.tag({ tag = "+pop", window = selector }))
    end
  end
  for _, w in ipairs(hl.get_windows()) do
    guard("rounding a floating window", round)(w)
    guard("setting a window's opacity", opacity_props)(w)
  end

  -- Shadows. Hyprland has one switch and look for every window. When any kind
  -- wants one: on, in the chosen look, with a rule taking it off tiled or
  -- floating windows if they don't want it; sidebars and pinned windows get
  -- theirs from their plugins. Otherwise off (also when another plugin had
  -- turned it on). The two rules always exist, and only their value changes:
  -- open windows take a replaced rule at once, but not a new one.
  local shadow_tiled, shadow_floating = value("tiled", "shadow") == true, value("floating", "shadow") == true
  local shadow_popped = value("popped", "shadow") == true
  apply_shadow()
  rule("window-style-tiled-no-shadow", { match = { float = false }, no_shadow = not shadow_tiled })
  rule("window-style-floating-no-shadow", { match = { float = true }, no_shadow = not shadow_floating })
  rule("window-style-popped-no-shadow", { match = { tag = "pop" }, no_shadow = not shadow_popped })
  rule("window-style-scratchpad-no-shadow", { match = SCRATCHPAD, no_shadow = value("scratchpad", "shadow") ~= true })

  guard("styling the menus", write_menus)()

  -- Sidebars and pinned windows: their plugins style them, asking `look`.
  if type(sidebar) == "table" and sidebar.retheme then
    sidebar.retheme()
  end
  if type(dock) == "table" and dock.restyle then
    dock.restyle()
  end
end

-- Menus: Omarchy's shell draws its menus, launcher, popups and notifications
-- itself, styled from ~/.config/omarchy/shell.toml (which it reloads on a
-- change). So the menus kind is written there: in each of those sections, the
-- border's colour, opacity and width, and the background's opacity; a value
-- not set anywhere is taken out, back to the theme's. Everything else in the
-- file stays. (Their rounding follows Hyprland's, so tiled windows'.)
local shell_file = home .. "/.config/omarchy/shell.toml"
local MENU_SECTIONS = { "menu", "launcher", "popups", "notifications" }

-- The shell.toml keys for a kind: the menus', or the bar's (with its islands'
-- rounding, which only the Island Bar plugin reads).
local function shell_values(kind)
  local colors, own = kind_colors(kind)
  local keys = {}
  local name = value(kind, "border_colour")
  if name ~= nil then
    local theme = value(kind, "theme")
    local current = theme == nil or theme == "current"
    if current and (name == "accent" or name == "foreground") then
      keys["border"] = name -- the shell follows theme changes itself
    else
      local rgb = name == "theme" and own[1] or colour_in(colors, name)
      if rgb then
        keys["border"] = "#" .. rgb
      end
    end
  end
  local opacity = value(kind, "border_opacity")
  if opacity ~= nil then
    keys["border-alpha"] = opacity
  end
  local width = border_width(kind)
  if width == nil and kind == "bar" and value(kind, "border") == true then
    width = 1 -- turned on without a width (the bar takes none from all windows)
  end
  if width ~= nil then
    keys["border-width"] = math.floor(width)
  end
  local background = value(kind, "background_opacity")
  if background ~= nil then
    keys["background-alpha"] = background
  end
  if kind == "bar" and value(kind, "rounding") ~= nil then
    keys["island-radius"] = math.floor(value(kind, "rounding"))
  end
  return keys
end

local MENU_KEYS = { "border", "border-alpha", "border-width", "background-alpha" }
local BAR_KEYS = { "border", "border-alpha", "border-width", "background-alpha", "island-radius" }

function write_menus()
  local menus, bar = shell_values("menus"), shell_values("bar")
  -- Each section's keys: the ones this plugin owns there, and what it wants.
  local owned, wants = {}, {}
  for _, sec in ipairs(MENU_SECTIONS) do
    owned[sec], wants[sec] = MENU_KEYS, menus
  end
  owned.bar, wants.bar = BAR_KEYS, bar
  local f = io.open(shell_file, "r")
  local text = f and f:read("a") or ""
  if f then
    f:close()
  end
  local function toml(v)
    if type(v) == "string" then
      return '"' .. v .. '"'
    end
    return (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", ""))
  end
  local out, section, done = {}, nil, {}
  local last -- the section's header or last setting, in `out`
  local function finish(sec)
    -- Keys still wanted in this section, added after its last setting (not
    -- after comments or blank lines, which may be about the next section).
    if sec and owned[sec] then
      for _, k in ipairs(owned[sec]) do
        if wants[sec][k] ~= nil and not (done[sec] and done[sec][k]) then
          last = last + 1
          table.insert(out, last, k .. " = " .. toml(wants[sec][k]))
        end
      end
    end
  end
  local seen = {}
  for line in (text .. (text:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
    local header = line:match("^%s*%[([%w._-]+)%]%s*$")
    if header then
      finish(section)
      section = header
      seen[header] = true
      done[header] = done[header] or {}
      out[#out + 1] = line
      last = #out
    else
      local key = section and owned[section] and line:match("^%s*([%w-]+)%s*=")
      local ours = false
      for _, k in ipairs(key and owned[section] or {}) do
        if key == k then
          ours = true
        end
      end
      if ours then
        if wants[section][key] ~= nil and not done[section][key] then
          out[#out + 1] = key .. " = " .. toml(wants[section][key])
          done[section][key] = true
          last = #out
        end
        -- (Not wanted: taken out.)
      else
        out[#out + 1] = line
        if line:match("^%s*[%w-]+%s*=") then
          last = #out
        end
      end
    end
  end
  finish(section)
  -- Sections not there yet, when something is wanted.
  local order = { "bar" }
  for _, sec in ipairs(MENU_SECTIONS) do
    order[#order + 1] = sec
  end
  for _, sec in ipairs(order) do
    if not seen[sec] and next(wants[sec]) then
      if #out > 0 and out[#out] ~= "" then
        out[#out + 1] = ""
      end
      out[#out + 1] = "[" .. sec .. "]"
      for _, k in ipairs(owned[sec]) do
        if wants[sec][k] ~= nil then
          out[#out + 1] = k .. " = " .. toml(wants[sec][k])
        end
      end
    end
  end
  local new = table.concat(out, "\n")
  while new:sub(-1) == "\n" do
    new = new:sub(1, -2)
  end
  new = new .. "\n"
  if new ~= text then
    -- Written through, so a link (dotfiles) stays a link.
    f = io.open(shell_file, "w")
    if f then
      f:write(new)
      f:close()
    end
  end
end

-- How a sidebar or pinned window looks, for the plugins that style them:
-- { border_size, active, inactive (colours, "rgba(...)"), rounding, shadow },
-- each nil to leave it to Hyprland. `colors` is another theme's colors.toml
-- (as text) to take the colour from, for a sidebar given a theme of its own.
local function look(kind, colors)
  if config[kind] == nil then
    return nil
  end
  local active, inactive = border_colours(kind, colors)
  local width = border_width(kind)
  local rounding = value(kind, "rounding")
  return {
    border_size = width and math.floor(width) or nil,
    active = active,
    inactive = inactive,
    rounding = rounding and math.floor(rounding) or nil,
    shadow = value(kind, "shadow") == true,
  }
end

-- Saving --------------------------------------------------------------------------

-- The file is this plugin's: written whole on every change from the panel
-- (a comment of yours in it isn't kept).
local config_file = home .. "/.config/omarchy/window-style.lua"
local ORDER = { "theme", "border", "border_size", "border_colour", "border_opacity",
  "border_colour_2", "border_opacity_2", "border_colour_3", "border_opacity_3", "border_angle", "border_colour_unfocused",
  "border_opacity_unfocused", "rounding", "shadow", "opacity", "opacity_unfocused", "background_opacity", "height", "gaps", "gaps_out" }
local function lua_value(v)
  if type(v) == "string" then
    return string.format("%q", v)
  elseif type(v) == "number" then
    return (string.format("%.3f", v):gsub("0+$", ""):gsub("%.$", ""))
  end
  return tostring(v)
end
-- A look's lines, at `indent`. The shared look always has its bar (even
-- empty), or the next load would take shell.toml's [bar] (another theme's
-- maybe) as its own.
local function look_lines(lines, look, indent, keep_bar)
  for _, kind in ipairs(KINDS) do
    local set = {}
    for _, option in ipairs(ORDER) do
      if look[kind][option] ~= nil then
        set[#set + 1] = indent .. "  " .. option .. " = " .. lua_value(look[kind][option]) .. ","
      end
    end
    if #set > 0 then
      lines[#lines + 1] = indent .. kind .. " = {"
      for _, l in ipairs(set) do
        lines[#lines + 1] = l
      end
      lines[#lines + 1] = indent .. "},"
    elseif kind == "bar" and keep_bar then
      lines[#lines + 1] = indent .. "bar = {},"
    end
  end
  for _, k in ipairs(LOOK_GLOBALS) do
    if look[k] ~= nil and look[k] ~= defaults[k] then
      lines[#lines + 1] = indent .. k .. " = " .. lua_value(look[k]) .. ","
    end
  end
end
-- `look_changed`: the look changed, so it's the current theme's from now on.
local function write_config(path)
  local lines = {
    "-- Window Style plugin: how windows look. Written by its settings panel",
    "-- (SUPER + ALT + W); edits here work too. `all` is every window; each",
    "-- kind sets only what differs from it. This is the look shared by every",
    "-- theme; `themes` has the looks of themes changed in the panel while in use.",
    "return {",
  }
  look_lines(lines, shared_look, "  ", true)
  for _, k in ipairs(GLOBALS) do
    if not is_look_global[k] and config[k] ~= defaults[k] then
      lines[#lines + 1] = "  " .. k .. " = " .. lua_value(config[k]) .. ","
    end
  end
  local names = {}
  for name in pairs(theme_looks) do
    names[#names + 1] = name
  end
  table.sort(names)
  if #names > 0 then
    lines[#lines + 1] = "  themes = {"
    for _, name in ipairs(names) do
      lines[#lines + 1] = "    [" .. string.format("%q", name) .. "] = {"
      look_lines(lines, theme_looks[name], "      ", false)
      lines[#lines + 1] = "    },"
    end
    lines[#lines + 1] = "  },"
  end
  lines[#lines + 1] = "}"
  -- Written through, so a link (dotfiles) stays a link.
  local f = io.open(path, "w")
  if f then
    f:write(table.concat(lines, "\n"), "\n")
    f:close()
  end
end
local function save(look_changed)
  if look_changed then
    if current_theme ~= "" then
      theme_looks[current_theme] = look_of(config)
    else
      shared_look = look_of(config)
    end
  end
  write_config(config_file)
end
-- The unsaved state, as the saved file would be with it (the current theme's
-- own look, or the shared one), without touching what is saved.
local function stash()
  local shared, looks = shared_look, theme_looks
  local copy = {}
  for name, l in pairs(theme_looks) do
    copy[name] = l
  end
  if current_theme ~= "" and theme_looks[current_theme] ~= nil then
    copy[current_theme] = look_of(config)
  else
    shared_look = look_of(config)
  end
  theme_looks = copy
  local ok, err = pcall(write_config, pending_file)
  shared_look, theme_looks = shared, looks
  if not ok then
    error(err, 0)
  end
end
local function mark()
  dirty = true
  stash()
end

-- Mission Control --------------------------------------------------------------------

-- The Mac Mission Control plugin reads mac_mission_control_config each time it
-- opens: the backdrop's values go into that table (made if the config has
-- none), next to whatever else the config put there (its keys, say).
local function apply_mission()
  if type(mac_mission_control_config) ~= "table" then
    mac_mission_control_config = {}
  end
  mac_mission_control_config.blur = config.mission_blur
  mac_mission_control_config.frost = config.mission_frost
  mac_mission_control_config.dim = config.mission_dim
end

-- Glass ------------------------------------------------------------------------------

-- Omarchy's glass (default/hypr/glass.lua, loaded with its Glassy toggles)
-- sets Hyprland's one blur for everything see-through. This loads after the
-- config, so its strength and dimming win; it leaves blur on or off as
-- Omarchy has it. A session rendering on the CPU keeps Omarchy's (blur costs
-- every frame there).

-- See-through terminals look laid over white in a light theme, milky glass
-- (black in a dark one, smoked):
-- the terminal's background at alpha `a` over a white layer that hides `w`
-- of what's behind is the same as one background, more solid, nearer white.
local function terminal_glass()
  local a = math.max(0.1, math.min(1, tonumber(config.glass_terminal_opacity) or defaults.glass_terminal_opacity))
  local bg = colour_in(theme_colors, "background")
  if bg == nil then
    return a, nil
  end
  -- A dark theme's the same over black: smoked glass.
  local hex, alpha = over_backing(bg, a)
  return alpha, hex
end

local function apply_glass()
  local light = light_theme()
  -- The wallpaper's frost is drawn by this plugin's shell service.
  local mode = GLASS_WALLPAPER[config.glass_wallpaper] and config.glass_wallpaper or defaults.glass_wallpaper
  local frost = math.max(0, math.min(100, tonumber(config.glass_wallpaper_blur) or defaults.glass_wallpaper_blur))
  hl.exec_cmd("omarchy-shell -q window-style-frost set " .. mode .. " " .. math.floor(frost + 0.5) .. " " .. (light and "light" or "dark"))
  if type(o) == "table" and type(o.software_rendering_defaults) == "function" and o.software_rendering_defaults() then
    return
  end
  local blur = math.max(0, math.min(100, tonumber(config.glass_blur) or defaults.glass_blur))
  local dim = math.max(0, math.min(100, tonumber(config.glass_dim) or defaults.glass_dim))
  hl.config({
    decoration = {
      blur = {
        -- 20 is Omarchy's size 4 with 2 passes; 100 is size 20 with 4.
        size = math.max(1, math.floor(blur / 5 + 0.5)),
        passes = blur <= 30 and 2 or blur <= 60 and 3 or 4,
        -- Light themes: frosted glass lifted brighter (Hyprland goes to 2),
        -- Dim still taking it down from there.
        brightness = (light and 1.2 or 1) - dim / 100,
        -- Glassy's colour boost (0.35) turns a light theme's frost into
        -- strong colour behind the text; held low there it stays pale.
        vibrancy = light and 0.1 or 0.35,
      },
    },
  })
end

-- Terminal effects ------------------------------------------------------------------

-- Ghostty's custom shaders: the cursor trail and the bloom. Ghostty can't hand
-- values to a shader, so each is written out from the plugin's own (ghostty/)
-- with the values filled in, to ~/.local/state/omarchy-window-style/ghostty/,
-- and listed in ~/.config/ghostty/window-style. Ghostty's config includes that
-- file (`config-file = ?window-style`, added the first time an effect is
-- turned on). Ghostty reloads its config on SIGUSR2; only when something
-- changed, as this runs on every Hyprland reload too.
local xdg_config = os.getenv("XDG_CONFIG_HOME")
if xdg_config == nil or xdg_config == "" then
  xdg_config = home .. "/.config"
end
local ghostty_dir = xdg_config .. "/ghostty"
local shader_dir = state_home .. "/omarchy-window-style/ghostty"

local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local text = f:read("a")
  f:close()
  return text
end

local function terminal_opacity()
  return math.max(0.1, math.min(1, tonumber(config.glass_terminal_opacity) or defaults.glass_terminal_opacity))
end

local function write_if_changed(path, text)
  if read_file(path) == text then
    return false
  end
  local f = io.open(path, "w")
  if not f then
    error("can't write " .. path)
  end
  f:write(text)
  f:close()
  return true
end

-- kitty and foot: their backgrounds see-through, under solid text (Glass's
-- "Keep text solid"). Each gets a file of the plugin's own, included from its
-- config once (appended through, so a dotfiles link stays a link); a config
-- never turned on is left alone. kitty reloads on SIGUSR1; foot reads it in
-- new windows.
local function apply_glass_terminals()
  local on = config.glass_text_solid
  local a, milk = terminal_glass()
  local alpha = string.format("%.2f", a)
  local kitty_dir = xdg_config .. "/kitty"
  local kitty_main = read_file(kitty_dir .. "/kitty.conf")
  if kitty_main ~= nil then
    local file = kitty_dir .. "/window-style.conf"
    local included = ("\n" .. kitty_main):find("\n%s*include%s+window%-style%.conf") ~= nil
    if on or included or read_file(file) ~= nil then
      local text = "# From the Window Style plugin (SUPER + ALT + W, Glass): written whole on every change.\n"
        .. (on and ("background_opacity " .. alpha .. "\n" .. (milk and ("background #" .. milk .. "\n") or "")) or "")
      local changed = write_if_changed(file, text)
      if not included then
        local f = io.open(kitty_dir .. "/kitty.conf", "a")
        if f then
          f:write((kitty_main:sub(-1) == "\n" and "" or "\n")
            .. "\n# See-through background (Glass) from the Window Style plugin: SUPER + ALT + W.\ninclude window-style.conf\n")
          f:close()
          changed = true
        end
      end
      if changed then
        hl.exec_cmd("pkill -USR1 -x kitty")
      end
    end
  end
  local foot_dir = xdg_config .. "/foot"
  local foot_main = read_file(foot_dir .. "/foot.ini")
  if foot_main ~= nil then
    local file = foot_dir .. "/window-style.ini"
    local line = "include=" .. file
    local included = foot_main:find(line, 1, true) ~= nil
    if on or included or read_file(file) ~= nil then
      write_if_changed(file, "# From the Window Style plugin (SUPER + ALT + W, Glass): written whole on every change.\n"
        .. (on and ("[colors-dark]\nalpha=" .. alpha .. "\n" .. (milk and ("background=" .. milk .. "\n") or "")
          .. "[colors-light]\nalpha=" .. alpha .. "\n" .. (milk and ("background=" .. milk .. "\n") or "")) or ""))
      if not included then
        -- In [main], after the theme's include, so it wins: after the last
        -- include line before the first other section, else at the top.
        local out, done, in_main = {}, false, true
        local lines_in = {}
        for l in (foot_main .. (foot_main:sub(-1) == "\n" and "" or "\n")):gmatch("([^\n]*)\n") do
          lines_in[#lines_in + 1] = l
        end
        local at = 0
        for n, l in ipairs(lines_in) do
          if l:match("^%s*%[") and not l:match("^%s*%[main%]") then
            break
          end
          if l:match("^%s*include%s*=") or l:match("^%s*%[main%]") then
            at = n
          end
        end
        for n, l in ipairs(lines_in) do
          if n == 1 and at == 0 then
            out[#out + 1] = line
          end
          out[#out + 1] = l
          if n == at then
            out[#out + 1] = line
          end
        end
        local f = io.open(foot_dir .. "/foot.ini", "w")
        if f then
          f:write(table.concat(out, "\n") .. "\n")
          f:close()
        end
      end
    end
  end
end

local function apply_terminal()
  local main = read_file(ghostty_dir .. "/config")
  if main == nil then
    return -- no Ghostty
  end
  local include = ghostty_dir .. "/window-style"
  local included = ("\n" .. main .. "\n"):find("\n%s*config%-file%s*=%s*%??window%-style%s*\n") ~= nil
  local any = config.terminal_trail or config.terminal_bloom or config.glass_text_solid
  -- Never turned on: Ghostty's folder is left alone.
  if not any and not included and read_file(include) == nil then
    return
  end
  local changed = false
  local lines = { "# Ghostty effects from the Window Style plugin (SUPER + ALT + W, Terminal tab).",
    "# Written whole on every change there." }
  local function shader(name, values)
    local text = read_file(WINDOW_STYLE_DIR .. "/ghostty/" .. name .. ".glsl")
    if text == nil then
      error("the plugin's ghostty/" .. name .. ".glsl is missing")
    end
    text = text:gsub("@(%u+)@", function(k)
      return values[k] and string.format("%.3f", values[k]) or nil
    end)
    local p = io.popen("mkdir -p " .. quote(shader_dir))
    if p then
      p:close()
    end
    local path = shader_dir .. "/" .. name .. ".glsl"
    if write_if_changed(path, text) then
      changed = true
    end
    lines[#lines + 1] = "custom-shader = " .. path
  end
  -- The trail first, so the bloom glows it too.
  if config.terminal_trail then
    shader("cursor-trail", {})
  end
  if config.terminal_bloom then
    shader("bloom", {
      STRENGTH = math.max(0, math.min(1, config.terminal_bloom_strength)),
      SIZE = math.max(1, math.min(30, config.terminal_bloom_size)),
    })
  end
  -- The trail moves on its own: Ghostty draws it only while animating.
  if config.terminal_trail then
    lines[#lines + 1] = "custom-shader-animation = true"
  end
  -- Solid text (Glass): the background alone is see-through.
  if config.glass_text_solid then
    local a, milk = terminal_glass()
    lines[#lines + 1] = string.format("background-opacity = %.2f", a)
    if milk then
      lines[#lines + 1] = "background = #" .. milk
    end
  end
  if write_if_changed(include, table.concat(lines, "\n") .. "\n") then
    changed = true
  end
  if any and not included then
    -- Appended: written through, so a link (dotfiles) stays a link.
    local f = io.open(ghostty_dir .. "/config", "a")
    if f then
      f:write((main:sub(-1) == "\n" and "" or "\n")
        .. "\n# Effects (cursor trail, bloom) from the Window Style plugin: SUPER + ALT + W, Terminal tab.\n"
        .. "config-file = ?window-style\n")
      f:close()
      changed = true
    end
  end
  if changed then
    hl.exec_cmd("pkill -USR2 -x ghostty")
  end
end

-- The gradient border's turning (Hyprland's borderangle animation).
local function apply_border_animation()
  local speed = BORDER_ANIMATION[config.border_animation] or 0
  if speed > 0 then
    hl.animation({ leaf = "borderangle", enabled = true, speed = speed, bezier = "linear",
      style = config.border_animation_repeat == "once" and "once" or "loop" })
  else
    hl.animation({ leaf = "borderangle", enabled = false })
  end
end

-- Titlebars ---------------------------------------------------------------------------

-- Whether Omarchy's titlebars plugin has the hover-over-the-bar and fade
-- options (a newer or patched build); without them hover-bar acts as
-- hover-buttons and there is no fade.
local function titlebar_has(option)
  local ok, v = pcall(hl.get_config, "plugin:hyprbars:" .. option)
  return ok and v ~= nil
end

-- The bar's options that Omarchy sets on every config load, just before it
-- adds the buttons; set again after it (from the buttons' hook below), and
-- at once from the panel.
local function titlebar_options()
  local o = {
    bar_height = math.max(16, math.min(64, math.floor(config.titlebar_height + 0.5))),
    icon_on_hover = config.titlebar_icons ~= "always",
    bar_buttons_alignment = config.titlebar_side == "left" and "left" or "right",
    bar_padding = math.max(0, math.min(60, math.floor(config.titlebar_padding + 0.5))),
  }
  if titlebar_has("icon_hover_area") then
    o.icon_hover_area = config.titlebar_icons == "hover-bar" and "bar" or "buttons"
  end
  if titlebar_has("icon_fade_ms") then
    o.icon_fade_ms = math.max(0, math.min(2000, math.floor(config.titlebar_fade + 0.5)))
  end
  return o
end
local function apply_titlebar()
  if not (hl.plugin and hl.plugin.hyprbars) then
    return
  end
  hl.config({ plugin = { hyprbars = titlebar_options() } })
end

-- Omarchy adds its buttons (×, ◫, □, −) with hl.plugin.hyprbars.add_button while
-- the config loads, and can't change them afterwards; this file is loaded by
-- the shell after that. So their style and size go in a small file written
-- here, ~/.config/hypr/window-style-titlebar.lua, which a line in hyprland.lua
-- (added here, once, before Omarchy's toggles) loads first: it wraps
-- add_button (and the plugin's loading, on a session's first config load) to
-- give the buttons this style and size, and sets the bar's options again
-- right after Omarchy does. A change to it reloads the config.
local titlebar_hook = home .. "/.config/hypr/window-style-titlebar.lua"
local titlebar_reloads = 0
local function titlebar_hook_text()
  local style = TITLEBAR_STYLES[config.titlebar_buttons]
  local icons = "nil"
  if style then
    icons = string.format('{ ["−"] = %q, ["□"] = %q, ["×"] = %q, ["◫"] = %q }', utf8.char(style[1]), utf8.char(style[2]), utf8.char(style[3]), utf8.char(style[4]))
  end
  local o = titlebar_options()
  local lights = TITLEBAR_LIGHTS[config.titlebar_buttons]
  local colours = "nil"
  if lights then
    local c = {}
    for n, rgb in ipairs(lights) do
      if rgb == "accent" then
        rgb = colour_in(theme_colors, "accent") or theme_active[1] or "ed6a5e"
      end
      c[n] = string.format("%q", "rgba(" .. rgb .. "ff)")
    end
    colours = string.format('{ ["−"] = %s, ["□"] = %s, ["×"] = %s, ["◫"] = %s }', c[1], c[2], c[3], c[4])
    -- The symbols in them: minus, plus, cross, columns (Font Awesome's, bolder
    -- and larger than the text characters at the plugin's 62% of the button).
    icons = string.format('{ ["−"] = %q, ["□"] = %q, ["×"] = %q, ["◫"] = %q }', utf8.char(0xf068), utf8.char(0xf067), utf8.char(0xf00d), utf8.char(0xf0db))
  end
  return table.concat({
    "-- Written by the Window Style plugin (SUPER + CTRL + ALT + S, All windows, Titlebar).",
    "-- Loaded from hyprland.lua before Omarchy adds its titlebar buttons; rewritten on every change.",
    "local icons = " .. icons,
    "local colours = " .. colours,
    -- Filled icons are solid shapes: in the theme's full foreground they glare,
    -- so they're drawn at part strength.
    "local dim = " .. ((config.titlebar_buttons == "circled-filled" or config.titlebar_buttons == "boxed-filled") and "0x8c" or "nil"),
    "local size = " .. math.max(10, math.min(48, math.floor(config.titlebar_button_size + 0.5))),
    "local left = " .. tostring(config.titlebar_side == "left"),
    string.format("local options = { bar_height = %d, bar_padding = %d, icon_on_hover = %s, icon_hover_area = %q, icon_fade_ms = %d, bar_buttons_alignment = %q%s }",
      o.bar_height, o.bar_padding, tostring(o.icon_on_hover or lights ~= nil), config.titlebar_icons == "hover-bar" and "bar" or "buttons",
      math.max(0, math.min(2000, math.floor(config.titlebar_fade + 0.5))), o.bar_buttons_alignment,
      lights and ', button_rounding = -1, inactive_button_color = "rgba(80808059)"' or ""),
    -- The titlebar's own clear background for the buttons (shared_bindings.lua)
    -- leaves coloured ones alone while this says so.
    "WINDOW_STYLE_TITLEBAR_COLOURS = colours ~= nil",
    "",
    "-- Options an older titlebars plugin doesn't have are left out.",
    "local function supported()",
    "  local o = {}",
    "  for k, v in pairs(options) do",
    "    -- An unknown option reads as nil (no error); setting one is a config error.",
    "    local ok, have = pcall(hl.get_config, \"plugin:hyprbars:\" .. k)",
    "    if ok and have ~= nil then o[k] = v end",
    "  end",
    "  return o",
    "end",
    "local function wrap()",
    "  local bars = hl.plugin and hl.plugin.hyprbars",
    "  if not bars or not bars.add_button or WINDOW_STYLE_TITLEBAR_HOOKED == bars.add_button then return end",
    "  local add_button = bars.add_button",
    "  local held = {}",
    "  -- Omarchy's buttons by their text icon, or by the shape a newer titlebar draws.",
    "  local shapes = { close = \"×\", tile = \"◫\", maximize = \"□\", minimize = \"−\" }",
    "  local ours = { [\"×\"] = true, [\"◫\"] = true, [\"□\"] = true, [\"−\"] = true }",
    "  bars.add_button = function(spec)",
    "    local was = type(spec) == \"table\" and (ours[spec.icon] and spec.icon or shapes[spec.shape])",
    "    if was then",
    "      -- Omarchy adds close first, right after setting the bar's options.",
    "      if was == \"×\" then",
    "        pcall(hl.config, { plugin = { hyprbars = supported() } })",
    "        -- Omarchy set its titlebar colours again (a workspace turning floating):",
    "        -- the Window Style plugin's back, once it's loaded.",
    "        if WINDOW_STYLE_RECOLOUR then pcall(WINDOW_STYLE_RECOLOUR) end",
    "      end",
    "      -- A shape is drawn instead of the icon: a style's icon needs it gone.",
    "      if icons and icons[was] then spec.icon = icons[was]; spec.shape = nil end",
    "      if dim and type(spec.fg_color) == \"string\" then",
    "        local hex = spec.fg_color:match(\"^rgba?%((%x%x%x%x%x%x)\")",
    "        if hex then spec.fg_color = string.format(\"rgba(%s%02x)\", hex, dim) end",
    "      end",
    "      if colours then",
    "        spec.bg_color = colours[was]",
    "        spec.fg_color = \"rgba(000000aa)\"",
    "      end",
    "      spec.size = size",
    "      -- On the left, the Mac's order: close, minimize, maximize, then tile",
    "      -- (Omarchy adds close, tile, maximize, minimize, the first one at the edge).",
    "      if left and (was == \"□\" or was == \"◫\") then held[was] = spec; return end",
    "      local r = add_button(spec)",
    "      if left and was == \"−\" then",
    "        for _, k in ipairs({ \"□\", \"◫\" }) do",
    "          if held[k] then add_button(held[k]); held[k] = nil end",
    "        end",
    "      end",
    "      return r",
    "    end",
    "    return add_button(spec)",
    "  end",
    "  WINDOW_STYLE_TITLEBAR_HOOKED = bars.add_button",
    "end",
    "wrap()",
    -- The gradient's turning, set while the config loads: set only afterwards
    -- (by the shell), every reload left it off for a moment, and a window
    -- whose turn ended then never turned again.
    (BORDER_ANIMATION[config.border_animation] or 0) > 0
      and string.format('pcall(hl.animation, { leaf = "borderangle", enabled = true, speed = %d, bezier = "linear", style = %q })',
        BORDER_ANIMATION[config.border_animation], config.border_animation_repeat == "once" and "once" or "loop")
      or "-- (the border gradient doesn't turn)",
    "if hl.plugin and hl.plugin.load then",
    "  local load = hl.plugin.load",
    "  hl.plugin.load = function(...)",
    "    local r = { load(...) }",
    "    wrap()",
    "    return table.unpack(r)",
    "  end",
    "end",
    "",
  }, "\n")
end
-- Writes the file (and the hyprland.lua line); true when it changed.
local function sync_titlebar_hook()
  local default = config.titlebar_buttons == defaults.titlebar_buttons and config.titlebar_button_size == defaults.titlebar_button_size
    and config.titlebar_height == defaults.titlebar_height and config.titlebar_icons == defaults.titlebar_icons
    and config.titlebar_fade == defaults.titlebar_fade and config.titlebar_side == defaults.titlebar_side
    and config.titlebar_padding == defaults.titlebar_padding and config.border_animation == defaults.border_animation and config.border_animation_repeat == defaults.border_animation_repeat
  -- Never set: nothing is written.
  if default and read_file(titlebar_hook) == nil then
    return false
  end
  local changed = write_if_changed(titlebar_hook, titlebar_hook_text())
  local main_path = home .. "/.config/hypr/hyprland.lua"
  local main = read_file(main_path)
  if main and not main:find("window-style-titlebar.lua", 1, true) then
    local line = '-- Added by the Window Style plugin: its titlebar buttons, before Omarchy adds them.\n'
      .. 'do local path = os.getenv("HOME") .. "/.config/hypr/window-style-titlebar.lua"; if io.open(path, "r") then dofile(path) end end\n'
    local at = main:find('require%("default%.hypr%.toggles"%)')
    if at then
      local f = io.open(main_path, "w")
      if f then
        f:write(main:sub(1, at - 1) .. line .. main:sub(at))
        f:close()
        changed = true
      end
    end
  end
  return changed
end

-- One change from the panel: applied at once, then saved. `option` nil-valued
-- (`value` nil) takes it out, back to all windows' (or Omarchy's).
local function set(kind, option, v)
  if config[kind] ~= nil and OPTIONS[option] then
    if v ~= nil and type(v) ~= OPTIONS[option] then
      return
    end
    config[kind][option] = v
  elseif option == nil and is_global[kind] then
    if type(v) ~= type(defaults[kind]) or (kind == "open_as" and not OPEN_AS[v])
        or (kind == "titlebar_buttons" and v ~= "omarchy" and not TITLEBAR_STYLES[v] and not TITLEBAR_LIGHTS[v])
        or (kind == "titlebar_side" and v ~= "right" and v ~= "left")
        or (kind == "border_animation" and BORDER_ANIMATION[v] == nil)
        or (kind == "border_animation_repeat" and v ~= "loop" and v ~= "once")
        or (kind == "titlebar_icons" and not TITLEBAR_ICONS[v])
        or (kind == "glass_wallpaper" and not GLASS_WALLPAPER[v]) then
      return
    end
    config[kind] = v
    -- Only that changes: the rest stays as it is.
    if kind == "open_as" then
      apply_open_as()
    elseif kind == "border_animation" or kind == "border_animation_repeat" then
      guard("animating the border", apply_border_animation)()
      guard("animating the border", sync_titlebar_hook)()
    elseif kind == "titlebar_buttons" or kind == "titlebar_button_size" or kind == "titlebar_side" then
      -- The buttons are added again on a config load (the preview kept).
      mark()
      guard("styling the titlebars", sync_titlebar_hook)()
      hl.exec_cmd("hyprctl reload")
      return
    elseif kind:sub(1, 9) == "titlebar_" then
      guard("styling the titlebars", apply_titlebar)()
      guard("colouring the titlebars", apply_titlebars)()
      guard("styling the titlebars", sync_titlebar_hook)()
      -- Open windows' bars take a new height or padding only on a config
      -- load: one, once the arrows rest.
      if kind == "titlebar_height" or kind == "titlebar_padding" then
        titlebar_reloads = (titlebar_reloads or 0) + 1
        local mine = titlebar_reloads
        hl.timer(function()
          if mine == titlebar_reloads then
            hl.exec_cmd("hyprctl reload")
          end
        end, { timeout = 600, type = "oneshot" })
      end
    elseif kind:sub(1, 9) == "terminal_" then
      guard("the terminal effects", apply_terminal)()
    elseif kind:sub(1, 8) == "mission_" then
      guard("the Mission Control backdrop", apply_mission)()
    elseif kind == "glass_text_solid" or kind == "glass_terminal_opacity" then
      -- Every window's opacity, and the terminals' backgrounds.
      guard("applying the window style", apply)()
      guard("the terminal effects", apply_terminal)()
      guard("the terminals' glass", apply_glass_terminals)()
    elseif kind:sub(1, 6) == "glass_" then
      guard("the glass", apply_glass)()
    else
      apply_shadow()
    end
    mark()
    return
  else
    return
  end
  apply()
  mark()
end

-- A kind (or everything, for "everything"; "terminal" for the terminal
-- effects) back to as if nothing were set.
local function reset(kind)
  if kind == "mission" then
    for _, k in ipairs(MISSION) do
      config[k] = defaults[k]
    end
    guard("the Mission Control backdrop", apply_mission)()
    mark()
    return
  end
  if kind == "terminal" then
    for _, k in ipairs(TERMINAL) do
      config[k] = defaults[k]
    end
    guard("the terminal effects", apply_terminal)()
    mark()
    return
  end
  -- Everything of the look: how windows open and the keys are the same for
  -- every theme, so they stay.
  if kind == "everything" then
    for _, k in ipairs(KINDS) do
      config[k] = {}
    end
    for _, k in ipairs(LOOK_GLOBALS) do
      config[k] = defaults[k]
    end
    for _, k in ipairs(TITLEBAR) do
      config[k] = defaults[k]
    end
    for _, k in ipairs(MISSION) do
      config[k] = defaults[k]
    end
    guard("the Mission Control backdrop", apply_mission)()
    for _, k in ipairs(GLASS) do
      config[k] = defaults[k]
    end
    guard("the glass", apply_glass)()
    guard("the terminal effects", apply_terminal)()
    guard("the terminals' glass", apply_glass_terminals)()
    config.border_animation = defaults.border_animation
    config.border_animation_repeat = defaults.border_animation_repeat
    guard("animating the border", apply_border_animation)()
  elseif config[kind] ~= nil then
    config[kind] = {}
  else
    return
  end
  apply()
  if kind == "everything" then
    guard("the terminal effects", apply_terminal)()
  end
  mark()
  if kind == "everything" then
    guard("styling the titlebars", sync_titlebar_hook)()
    hl.exec_cmd("hyprctl reload") -- the titlebar buttons as Omarchy's again
  end
end

-- Every theme takes the look in use: it becomes the shared look, and the looks
-- themes had of their own are gone. What's on screen doesn't change.
local function share_look()
  shared_look = look_of(config)
  theme_looks = {}
  save(false)
end

-- The panel's Save: the changes become this theme's own look ("theme"), or
-- every theme's ("all": the looks themes had of their own are gone). How
-- windows open, the keys and the titlebars are the same for every theme.
local function commit(scope)
  if scope == "all" then
    share_look()
  else
    save(true)
  end
  os.remove(pending_file)
  dirty = false
end

-- Closing the panel unsaved: back to what is saved (a config load reads it,
-- and puts back the titlebar buttons too).
local function discard()
  if not dirty then
    return
  end
  os.remove(pending_file)
  dirty = false
  hl.exec_cmd("hyprctl reload")
end

-- The settings panel -----------------------------------------------------------------

local function json_string(v)
  return '"' .. tostring(v):gsub('[%c"\\]', function(c)
    return string.format("\\u%04x", c:byte())
  end) .. '"'
end
local function json(v)
  if type(v) == "string" then
    return json_string(v)
  elseif type(v) == "number" then
    return string.format("%.4g", v)
  elseif type(v) == "boolean" then
    return tostring(v)
  end
  return "null"
end

-- SUPER + ALT + W (or the Sidebar plugin's settings): StylePanel.qml with
-- every kind's options as set (null: from all windows, or Omarchy's), and the
-- theme's colours to pick from. `tab` opens it on that kind.
local function open(tab, index)
  local kinds = {}
  for _, kind in ipairs(KINDS) do
    local parts = {}
    for _, option in ipairs(ORDER) do
      parts[#parts + 1] = json_string(option) .. ":" .. json(config[kind][option])
    end
    kinds[#kinds + 1] = json_string(kind) .. ":{" .. table.concat(parts, ",") .. "}"
  end
  -- Each kind's colours to pick from, from its theme: that theme's own border
  -- colour, its accent, its text colour and its palette.
  local palettes, unfocused = {}, {}
  for _, kind in ipairs(KINDS) do
    local colors, a, i = kind_colors(kind)
    local colours = {}
    local function add(name, label, hex)
      if hex then
        colours[#colours + 1] = string.format('{"name":%s,"label":%s,"hex":%s}', json_string(name),
          json_string(label), json_string("#" .. hex))
      end
    end
    -- "theme's border" is always the theme in use's (as the border it sets).
    add("theme", "theme's border", theme_active[1] or a[1])
    add("accent", "accent", colour_in(colors, "accent"))
    add("foreground", "text colour", colour_in(colors, "foreground"))
    add("background", "background", colour_in(colors, "background"))
    for n = 1, 6 do
      add("color" .. n, "palette " .. n, colour_in(colors, "color" .. n))
    end
    for n = 9, 14 do
      add("color" .. n, "bright " .. (n - 8), colour_in(colors, "color" .. n))
    end
    palettes[#palettes + 1] = json_string(kind) .. ":[" .. table.concat(colours, ",") .. "]"
    unfocused[#unfocused + 1] = json_string(kind) .. ":" .. json_string(i[1] and ("#" .. i[1]) or "")
  end
  -- The installed themes, by folder name.
  local themes, seen = {}, {}
  local p = io.popen("ls -1 " .. quote(home .. "/.config/omarchy/themes") .. " " .. quote(omarchy_path .. "/themes")
    .. " 2>/dev/null")
  if p then
    for name in p:lines() do
      if name:match("^[%w._-]+$") and not seen[name] and theme_colors_of(name) then
        seen[name] = true
        themes[#themes + 1] = name
      end
    end
    p:close()
  end
  table.sort(themes)
  for n, name in ipairs(themes) do
    local label = name:gsub("[-_]", " "):gsub("(%a)(%w*)", function(x, y) return x:upper() .. y end)
    themes[n] = string.format('{"slug":%s,"label":%s}', json_string(name), json_string(label))
  end
  local current_name = ""
  local cf = io.open(state_home .. "/omarchy/current/theme.name", "r")
  if cf then
    current_name = (cf:read("l") or "")
    cf:close()
  end
  local present = {
    '"sidebars":' .. tostring(type(sidebar) == "table"),
    '"pinned":' .. tostring(type(dock) == "table"),
    '"mission":' .. tostring(type(mac_mission_control) == "table"),
  }
  local other_looks = false
  for name in pairs(theme_looks) do
    other_looks = other_looks or name ~= current_theme
  end
  local m = hl.get_active_monitor()
  local payload = string.format(
    '{"monitor":%s,"dirty":%s,"tab":%s,"index":%d,"kinds":{%s},"present":{%s},"palettes":{%s},"unfocused":{%s},'
      .. '"themes":[%s],"current_theme":%s,"theme_look":%s,"other_theme_looks":%s,"sidebar":%s,"agent":%s,'
      .. '"omarchy":{"border_size":%d,"rounding":%d,"gaps":%d,"gaps_out":%d,"height":%s},"shadow":{"look":%s,"size":%s,"opacity":%s,"unfocused":%s,'
      .. '"open_as":%s,"terminal_trail":%s,"terminal_bloom":%s,"terminal_bloom_strength":%s,"terminal_bloom_size":%s,'
      .. '"titlebar_buttons":%s,"titlebar_button_size":%s,"titlebar_height":%s,"titlebar_icons":%s,"titlebar_fade":%s,"titlebar_side":%s,"titlebar_padding":%s,"titlebar_fades":%s,"border_animation":%s,"border_animation_repeat":%s,"theme_border":%s,"titlebar_colour":%s,"titlebar_browser":%s,"titlebar_opacity":%s,"titlebar_opacity_windows":%s,"mission_blur":%s,"mission_frost":%s,"mission_dim":%s,"glass_blur":%s,"glass_dim":%s,"glass_wallpaper":%s,"glass_wallpaper_blur":%s,"glass_text_solid":%s,"glass_terminal_opacity":%s}}',
    json_string(m and m.name or ""), tostring(dirty), json_string(tab or "all"), tonumber(index) or 0, table.concat(kinds, ","),
    table.concat(present, ","), table.concat(palettes, ","), table.concat(unfocused, ","),
    table.concat(themes, ","), json_string(current_name), tostring(theme_looks[current_theme] ~= nil), tostring(other_looks),
    -- The Sidebar plugin's own look options (dim behind, margin), on the
    -- Sidebars tab.
    (type(sidebar) == "table" and sidebar.style_options) and sidebar.style_options() or "null",
    -- The Agent Sidebar plugin's open_as, on All windows.
    (type(agent_sidebar) == "table" and agent_sidebar.open_as) and ('{"open_as":' .. json(agent_sidebar.open_as()) .. "}") or "null",
    omarchy_border_size, omarchy_rounding, omarchy_gaps, omarchy_gaps_out, json(OMARCHY_HEIGHT),
    json(config.shadow_look), json(config.shadow_size), json(config.shadow_opacity),
    json(config.shadow_unfocused), json(config.open_as), json(config.terminal_trail), json(config.terminal_bloom),
    json(config.terminal_bloom_strength), json(config.terminal_bloom_size),
    json(config.titlebar_buttons), json(config.titlebar_button_size), json(config.titlebar_height),
    json(config.titlebar_icons), json(config.titlebar_fade), json(config.titlebar_side), json(config.titlebar_padding), tostring(titlebar_has("icon_fade_ms")), json(config.border_animation), json(config.border_animation_repeat),
    -- The border windows get when no colour is set: the current theme's.
    json(theme_active[1] and ("#" .. theme_active[1]) or ""), json(config.titlebar_colour), json(config.titlebar_browser),
    config.titlebar_opacity < 0 and "null" or json(config.titlebar_opacity), json(value("floating", "opacity") or 1),
    json(config.mission_blur), json(config.mission_frost), json(config.mission_dim),
    json(config.glass_blur), json(config.glass_dim), json(config.glass_wallpaper), json(config.glass_wallpaper_blur),
    json(config.glass_text_solid), json(config.glass_terminal_opacity))
  hl.exec_cmd("omarchy-shell -q window-style-panel open " .. quote(payload))
end

-- Mode keys -------------------------------------------------------------------------

-- A window's mode: "drawer" (in a sidebar), "popped" (SUPER + O), "docked"
-- (pinned otherwise: the Dock plugin's), or "workspace" (as its workspace is).
local function mode_of(w)
  if is_sidebar(w) then
    return "drawer"
  elseif w.pinned and is_popped(w) then
    return "popped"
  elseif w.pinned then
    return "docked"
  end
  return "workspace"
end

-- The user's own pop-out (dotfiles) when there is one, else Omarchy's (which
-- toggles floating: a floating window would be tiled). Hyprland's own PATH may
-- lack ~/.local/bin, so that's looked in too.
local function pop()
  hl.exec_cmd([[p=$(command -v pop-window || ls "$HOME/.local/bin/pop-window" 2>/dev/null) ]]
    .. [[&& exec "$p" || exec omarchy-hyprland-window-pop]])
end

local function dock_toggle()
  if type(dock) == "table" and dock.toggle then
    dock.toggle()
  else
    notify("Docking needs the Dock plugin: https://github.com/motorstreak/omarchy-dock")
  end
end

local function drawer_toggle()
  if type(sidebar) == "table" and sidebar.convert then
    sidebar.convert()
  else
    notify("The drawer needs the Sidebar plugin: https://github.com/motorstreak/omarchy-sidebar")
  end
end

-- Out of a drawer: to the workspace on its screen (the Sidebar plugin lets go
-- of it as it leaves; its own convert key may only make drawers).
local function leave_drawer()
  local w = hl.get_active_window()
  local regular = w and w.monitor and w.monitor.active_workspace
  if regular == nil then
    return
  end
  local target = tonumber(regular.name) and regular.name or ("name:" .. regular.name)
  hl.dispatch(hl.dsp.window.move({ workspace = target, window = "address:" .. w.address }))
end

-- Each acts on the focused window: into its mode, and out of it.
local TOGGLE = { popped = pop, docked = dock_toggle, drawer = drawer_toggle }
local LEAVE = { popped = pop, docked = dock_toggle, drawer = leave_drawer }

-- Whether a regular workspace floats: Omarchy's saved mode for it (SUPER + L),
-- or its default one.
local function read_mode(path)
  local f = io.open(path, "r")
  if f == nil then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text:match('mode%s*=%s*"(%a+)"') or text:match('default%s*=%s*"(%a+)"')
end
local function workspace_floats(name)
  local dir = state_home .. "/omarchy/workspace-layouts/"
  local mode = read_mode(dir .. tostring(name) .. ".lua") or read_mode(dir .. "default.lua")
  return mode == "floating"
end

-- Back in its workspace (once out of its mode has settled): floating or tiled
-- as the workspace is. Popping back in returns a window to what it was before,
-- and undocking leaves it floating, either of which may not be the workspace's.
local function settle(address)
  hl.timer(guard("putting the window back", function()
    local w = hl.get_window(address)
    if w == nil or mode_of(w) ~= "workspace" then
      return
    end
    local ws = w.workspace and w.workspace.name or ""
    if not tonumber(ws) or (w.fullscreen or 0) ~= 0 then
      return
    end
    local floats = workspace_floats(ws)
    if floats ~= w.floating then
      hl.dispatch(hl.dsp.window.float({ action = floats and "enable" or "disable", window = address }))
    end
    if floats then
      fit_soon(address)
    end
  end), { timeout = 400, type = "oneshot" })
end

-- The window into `mode`: out of the one it's in first, then (once that has
-- settled, focused again) in.
local function enter(mode)
  local w = hl.get_active_window()
  if w == nil then
    return
  end
  local now = mode_of(w)
  if now == mode then
    return
  end
  if now == "workspace" then
    TOGGLE[mode]()
    return
  end
  local address = "address:" .. w.address
  LEAVE[now]()
  hl.timer(guard("changing the window's mode", function()
    local again = hl.get_window(address)
    if again == nil or mode_of(again) == mode then
      return
    end
    hl.dispatch(hl.dsp.focus({ window = address }))
    hl.timer(guard("changing the window's mode", function()
      local active = hl.get_active_window()
      if active and active.address == again.address and mode_of(active) ~= mode then
        TOGGLE[mode]()
      end
    end), { timeout = 50, type = "oneshot" })
  end), { timeout = 400, type = "oneshot" })
end

-- key_mode: a popped, docked or drawer window back to its workspace's mode;
-- otherwise the workspace between tiled and floating (Omarchy's layouts, as
-- SUPER + L cycles them: scrolling counts as tiled). On a special workspace
-- (the scratchpad), just this window, as Omarchy's SUPER + T.
local function mode_key()
  local w = hl.get_active_window()
  local now = w and mode_of(w) or "workspace"
  if now ~= "workspace" then
    LEAVE[now]()
    settle("address:" .. w.address)
    return
  end
  local ws = w and w.workspace and w.workspace.name or (hl.get_active_workspace() or {}).name or ""
  if ws:sub(1, 8) == "special:" or not tonumber(ws) then
    if w then
      hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    end
    return
  end
  hl.exec_cmd([[case "$(omarchy-hyprland-workspace-layout-current)" in
    dwindle) omarchy-hyprland-workspace-layout-toggle back ;;
    *) omarchy-hyprland-workspace-layout-toggle ;;
  esac]])
end

local bound_keys = {}
local function bind_mode_keys()
  for _, k in ipairs(bound_keys) do
    hl.unbind(k)
  end
  bound_keys = {}
  if not config.mode_keys then
    return
  end
  local keys = {
    { config.key_mode, "Workspace tiled / floating, or the window back to it", mode_key },
    { config.key_pop, "Pop the window out", function() enter("popped") end },
    { config.key_dock, "Dock the window to the screen edge", function() enter("docked") end },
    { config.key_drawer, "Make the window a drawer", function() enter("drawer") end },
  }
  for _, k in ipairs(keys) do
    if type(k[1]) == "string" and k[1] ~= "" then
      hl.unbind(k[1])
      o.bind(k[1], k[2], guard(k[2]:lower(), k[3]))
      bound_keys[#bound_keys + 1] = k[1]
    end
  end
end

local PANEL_KEY = "SUPER + ALT + W"
hl.unbind(PANEL_KEY)
o.bind(PANEL_KEY, "Window style", guard("opening the window style", function()
  open("all")
end))

-- For the plugins, the settings panel and tests.
window_style = {
  look = look,
  adopt = adopt,
  value = value,
  border_colours = border_colours,
  config = config,
  set = set,
  reset = reset,
  share_look = share_look,
  browser_colour = browser_colour,
  commit = commit,
  discard = discard,
  open = open,
  apply = apply,
  write_menus = write_menus,
  -- The Sidebar plugin leaves SUPER + T alone while this has it (key_mode set
  -- to Omarchy's SUPER + T).
  mode_keys = function()
    return config.mode_keys == true and config.key_mode == "SUPER + T"
  end,
  -- The mode keys' actions: enter("popped" | "docked" | "drawer"), mode_key().
  enter = enter,
  mode_key = mode_key,
}

-- The mode keys, now and once everything else has loaded (the Dock, the
-- Sidebar and the user's own bindings bind some of the same keys).
guard("binding the mode keys", bind_mode_keys)()
hl.timer(guard("binding the mode keys", bind_mode_keys), { timeout = 100, type = "oneshot" })

-- Sidebars and pinned windows already styled before this loaded get these
-- looks once the others have loaded too.
guard("applying the window style", apply)()
guard("the terminal effects", apply_terminal)()
guard("the terminals' glass", apply_glass_terminals)()
guard("the Mission Control backdrop", apply_mission)()
guard("the glass", apply_glass)()
guard("animating the border", apply_border_animation)()
-- The titlebars: this theme's settings may differ from what the config just
-- loaded with (a theme change); then the file is rewritten and the config
-- loaded again, once.
do
  local ok, changed = pcall(sync_titlebar_hook)
  if not ok then
    guard("styling the titlebars", error)(changed)
  elseif changed then
    hl.exec_cmd("hyprctl reload")
  else
    guard("styling the titlebars", apply_titlebar)()
  end
end
hl.timer(guard("restyling sidebars and pinned windows", function()
  if type(sidebar) == "table" and sidebar.retheme then
    sidebar.retheme()
  end
  if type(dock) == "table" and dock.restyle then
    dock.restyle()
  end
end), { timeout = 50, type = "oneshot" })

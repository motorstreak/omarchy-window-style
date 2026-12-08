import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The window style panel (SUPER + ALT + W): a tab for all windows and
// one for each kind (tiled, floating, popped out, the scratchpad, and sidebars and pinned windows when
// their plugins are installed). A kind's tab shows its own values, and the
// ones it takes from all windows dimmed; changing one sets it for that kind,
// Backspace hands it back. Each change is applied at once and saved by
// hypr/style.lua (window_style.set). Looks are remembered per theme: a change
// is saved as the current theme's own look (how windows open stays the same
// for every theme), and "Set all other themes to this style" gives every theme
// the look in use, deleting the looks other themes had of their own.
Scope {
  id: root

  property bool open: false
  // Changes preview at once and are kept only with Save (this theme, or all
  // themes); closing unsaved undoes them (style.lua's commit / discard).
  property bool dirty: false
  property bool saveMenu: false
  property int saveChoice: 0 // 0 this theme, 1 all themes
  function commit(all) {
    Quickshell.execDetached(["hyprctl", "eval", "window_style.commit('" + (all ? "all" : "theme") + "')"])
    dirty = false
    saveMenu = false
    themeLook = !all && currentTheme !== ""
    if (all) otherThemeLooks = false
  }
  // Closed by the person (Esc, a click outside): unsaved changes undone.
  function dismiss() {
    if (dirty) Quickshell.execDetached(["hyprctl", "eval", "window_style.discard()"])
    dirty = false
    saveMenu = false
    open = false
  }
  property string monitor: ""
  property var kinds: ({}) // kind -> option -> value or null
  property var present: ({})
  property var palettes: ({}) // kind -> [{ name, label, hex }], from its theme
  property var unfocusedHex: ({}) // kind -> its theme's own unfocused border colour
  property var themes: [] // [{ slug, label }]
  property string currentTheme: ""
  property bool themeLook: false // the current theme has its own look
  property bool otherThemeLooks: false // another theme has its own look
  property bool confirmingShared: false
  readonly property var colours: palettes[tab] || []
  property var omarchy: ({})
  property var shadow: ({}) // { look, size, opacity, unfocused, open_as }: the options for every window
  property var sidebarOptions: null // the Sidebar plugin's { dim, margin }
  property var agentOptions: null // the Agent Sidebar plugin's { open_as }
  property var sidebarPending: ({}) // changed, to be saved
  property string tab: "all"

  // The Island Bar plugin, and whether it is the bar in use (shell.json's
  // bar.id). Its on/off row switches bars with `omarchy bar use`.
  property bool islandBarInstalled: false
  property string barId: ""
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/plugins/island-bar/manifest.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.islandBarInstalled = true
    onLoadFailed: root.islandBarInstalled = false
    onFileChanged: reload()
  }
  // Omarchy's Glassy windows: on while its toggle file is there. The Glass
  // row switches it with `omarchy hyprland window transparency`, then puts
  // this plugin's opacity rules back on top of Glassy's (its rule for every
  // window can otherwise land after them, and a focused browser goes glassy).
  property bool glassy: false
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/toggles/hypr/window-glassy.lua"
    watchChanges: true
    printErrors: false
    onLoaded: root.glassy = true
    onLoadFailed: root.glassy = false
    onFileChanged: reload()
  }
  Process {
    id: glassSwitch
    onExited: reapply.restart()
  }
  Timer {
    id: reapply
    interval: 800
    onTriggered: Quickshell.execDetached(["hyprctl", "eval", "window_style.apply()"])
  }
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onLoaded: {
      try {
        var config = JSON.parse(text())
        root.barId = config && config.bar && config.bar.id ? String(config.bar.id) : ""
      } catch (e) {}
    }
    onFileChanged: reload()
  }
  // Whose look a tab's unset rows take: popped-out windows take floating ones',
  // the scratchpad's tiled ones'.
  readonly property string parentLook: tab === "popped" ? "floating windows'" : tab === "scratchpad" ? "tiled windows'" : "all windows'"
  property int index: 0
  property bool confirming: false

  // Nerd Font icons (the shell font carries them) for the kinds and the groups.
  readonly property var kindIcons: ({ all: String.fromCodePoint(0xf056e), tiled: String.fromCodePoint(0xf056d), floating: String.fromCodePoint(0xf05b2), popped: String.fromCodePoint(0xf03cc), scratchpad: String.fromCodePoint(0xf0219), sidebars: "\uebf3", pinned: String.fromCodePoint(0xf0403), terminal: "\uf489", mission: String.fromCodePoint(0xf0570), menus: String.fromCodePoint(0xf035c), bar: "\ueb7f" })
  readonly property var sectionIcons: ({ "Bar": "\ueb7f", "Theme": String.fromCodePoint(0xf03d8), "Border": String.fromCodePoint(0xf05af),
    "Look": String.fromCodePoint(0xf05cc), "Shadow": String.fromCodePoint(0xf0637), "Gaps": String.fromCodePoint(0xf084e), "Titlebar": String.fromCodePoint(0xf2d0),
    "Size": String.fromCodePoint(0xf0293), "Sidebar": "\uebf3", "Ghostty effects": String.fromCodePoint(0xf02a0),
    "New windows": String.fromCodePoint(0xf0704), "Themes": String.fromCodePoint(0xf08b5), "Backdrop": String.fromCodePoint(0xf0570) })
  readonly property var tabs: {
    var list = [{ kind: "all", label: "All windows" }, { kind: "tiled", label: "Tiled" }, { kind: "floating", label: "Floating" },
      { kind: "popped", label: "Popped out" }, { kind: "scratchpad", label: "Scratchpad" }]
    if (present.sidebars) list.push({ kind: "sidebars", label: "Sidebars" })
    // The Dock plugin's windows (the kind is "pinned"; Omarchy's pop-outs are pinned too).
    if (present.pinned) list.push({ kind: "pinned", label: "Docked" })
    list.push({ kind: "terminal", label: "Terminal" })
    // The Mac Mission Control plugin's backdrop, when it's installed.
    if (present.mission) list.push({ kind: "mission", label: "Mission Control" })
    list.push({ kind: "menus", label: "Menus" })
    list.push({ kind: "bar", label: "Bar" })
    return list
  }

  readonly property var options: [
    { key: "theme", label: "Theme", hint: "The Omarchy theme its colours come from", type: "theme" },
    { key: "border", label: "Border", hint: "Off: no border, whatever the rows below say", type: "bool" },
    { key: "border_colour", label: "First colour", hint: "The focused border's colour (the first of a gradient), from the theme's colours", type: "colour", needs: "border" },
    { key: "border_opacity", label: "First colour opacity", hint: "Focused; 0 is clear, 100 solid", type: "number", min: 0, max: 1, step: 0.05, unit: "%", needs: "border" },
    { key: "border_colour_2", label: "Second colour", hint: "Makes the focused border a gradient; none: one colour", type: "colour", needs: "border", unset: "none" },
    { key: "border_opacity_2", label: "Second colour opacity", hint: "0 is clear, 100 solid; unset: as the first", type: "number", min: 0, max: 1, step: 0.05, unit: "%", needs: "border", unset: "as first", start: 1 },
    { key: "border_colour_3", label: "Third colour", hint: "A third colour in the gradient", type: "colour", needs: "border", unset: "none" },
    { key: "border_opacity_3", label: "Third colour opacity", hint: "0 is clear, 100 solid; unset: as the first", type: "number", min: 0, max: 1, step: 0.05, unit: "%", needs: "border", unset: "as first", start: 1 },
    { key: "border_angle", label: "Gradient angle", hint: "Which way the gradient runs", type: "number", min: 0, max: 345, step: 15, unit: "°", needs: "border", unset: "45°", start: 45 },
    { key: "border_colour_unfocused", label: "Unfocused border colour", hint: "From the theme's colours", type: "colour", needs: "border", unfocused: true },
    { key: "border_size", label: "Border width", hint: "Omarchy's windows have 2", type: "number", min: 0, max: 20, step: 1, unit: "px", needs: "border" },
    { key: "border_opacity_unfocused", label: "Unfocused border opacity", hint: "0 is clear, 100 solid", type: "number", min: 0, max: 1, step: 0.05, unit: "%", needs: "border" },
    { key: "rounding", label: "Rounding", hint: "Corner radius", type: "number", min: 0, max: 50, step: 2, unit: "px" },
    { key: "shadow", label: "Shadow", hint: "In the look set on All windows", type: "bool" },
    { key: "opacity", label: "Window opacity", hint: "Focused; Omarchy's is 98.5%", type: "number", min: 0.5, max: 1, step: 0.01, unit: "%" },
    { key: "opacity_unfocused", label: "Unfocused window opacity", hint: "Omarchy's is 96%", type: "number", min: 0.5, max: 1, step: 0.01, unit: "%" }
  ]
  // On All windows only: the one shadow look every window shares.
  readonly property var shadowRows: [
    { key: "shadow_look", label: "Shadow look", hint: "One for every window: a glow in the accent colour, or a dark shadow", type: "enum", options: ["glow", "shadow"], global: true },
    { key: "shadow_size", label: "Shadow size", hint: "How far it reaches", type: "number", min: 1, max: 60, step: 1, unit: "px", global: true },
    { key: "shadow_opacity", label: "Shadow strength", hint: "0 is clear, 100 solid", type: "number", min: 0, max: 1, step: 0.05, unit: "%", global: true },
    { key: "shadow_unfocused", label: "Shadow on unfocused windows", hint: "Off: only the focused window has one", type: "bool", global: true }
  ]
  // On All windows: Omarchy's Glassy windows, and how frosted the glass is.
  readonly property var glassRows: [
    { key: "_glass", label: "Glass", hint: "See-through windows blur what is behind them (Omarchy's Glassy); off: plainly see-through. Needs window opacity below 100%", type: "bool", glassy: true },
    { key: "glass_blur", label: "Blur", hint: "How blurred what shows through is; Omarchy's is 20. Also the glassy bar, dock and menus", type: "number", min: 0, max: 100, step: 5, unit: "", global: true, needs: "_glass" },
    { key: "glass_dim", label: "Dim", hint: "How much darker it is; Omarchy's is 25, 0 keeps it bright", type: "number", min: 0, max: 100, step: 5, unit: "", global: true, needs: "_glass" },
    { key: "glass_text_solid", label: "Keep text solid", hint: "Windows don't fade (it fades their text too); terminals get a see-through background instead. Other apps are solid", type: "bool", global: true },
    { key: "glass_terminal_opacity", label: "Terminal background", hint: "kitty, Ghostty and foot (new foot windows); 0 is clear, 100 solid", type: "number", min: 0.3, max: 1, step: 0.05, unit: "%", global: true, needs: "glass_text_solid" },
    { key: "glass_wallpaper", label: "Frost the wallpaper", hint: "A blurred wallpaper too: while a window has focus (click the desktop to clear it), or always", type: "enum",
      options: ["off", "focus", "always"], labels: { off: "Off", focus: "While a window has focus", always: "Always" }, global: true },
    { key: "glass_wallpaper_blur", label: "Wallpaper blur", hint: "How frosted the wallpaper is; 30 is light", type: "number", min: 0, max: 100, step: 5, unit: "", global: true, needs: "glass_wallpaper" }
  ]
  readonly property var glassDefaults: ({ glass_blur: 20, glass_dim: 25, glass_wallpaper: "off", glass_wallpaper_blur: 30, glass_text_solid: false, glass_terminal_opacity: 0.75 })
  // On All windows: how new windows open (every window but dialogs and the agent's).
  readonly property var openRows: [
    { key: "open_as", label: "Open new windows as", hint: "Workspace: as its layout says (Super + L); floating: centred, Super + T tiles one; popped: as Super + O; docked: Dock plugin", type: "enum",
      options: ["workspace", "tiled", "floating", "popped", "docked"], global: true }
  ]
  // Menus (Omarchy's shell draws them): the border, and how solid their
  // background is. Their rounding is shown, not set: the shell has one
  // rounding for all it draws, tiled windows' (Hyprland's own).
  readonly property var menuKeys: ["theme", "border", "border_colour", "border_size", "border_opacity"]
  readonly property var menuRows: options.filter(function(r) { return menuKeys.indexOf(r.key) >= 0 }).concat([
    { key: "background_opacity", label: "Background opacity", hint: "Menus, launcher, popups and notifications", type: "number", min: 0.3, max: 1, step: 0.02, unit: "%" },
    { key: "rounding", label: "Rounding", hint: "Always tiled windows': set it there (or on All windows)", type: "number", unit: "px", follows: "tiled" }
  ])
  // On Sidebars: the Sidebar plugin's own look options, shown and saved
  // through it (its settings leave them to this panel).
  readonly property var sidebarRows: [
    { key: "dim", label: "Dim behind", hint: "How much the rest of the screen dims while a sidebar shows", type: "number", min: 0, max: 1, step: 0.05, unit: "%", sidebar: true },
    { key: "margin", label: "Margin", hint: "Gap to the screen edges and the bar", type: "number", min: 0, max: 120, step: 4, unit: "px", sidebar: true }
  ]
  // The bar: Omarchy's bar's background, and the Island Bar plugin's islands
  // (their border and corners). Unset rows take nothing from All windows.
  readonly property var islandRows: islandBarInstalled ? [
    { key: "_islands", label: "Islands", hint: "Island Bar plugin: each section on its own floating island; off: Omarchy's full-width bar", type: "bool", islands: true }
  ] : []
  readonly property var barRows: islandRows.concat(options.filter(function(r) { return menuKeys.indexOf(r.key) >= 0 }).map(function(r) {
    // Turned on without a width, the border is 1 px.
    return r.key === "border_size" ? Object.assign({}, r, { unset: "1 px" }) : r
  }).concat([
    { key: "background_opacity", label: "Background opacity", hint: "The bar, or its islands; 0 is clear", type: "number", min: 0, max: 1, step: 0.05, unit: "%" },
    { key: "rounding", label: "Island rounding", hint: "The islands' corner radius (Island Bar plugin)", type: "number", min: 0, max: 30, step: 1, unit: "px", unset: "fully round" }
  ]))
  // On Scratchpad: its windows' rounding is tiled windows' (Hyprland rounds
  // tiled windows as one), and the space between them.
  readonly property var scratchpadRows: options.map(function(r) {
    return r.key === "rounding" ? { key: "rounding", label: "Rounding", hint: "Always tiled windows': set it there (or on All windows)", type: "number", unit: "px", follows: "tiled" } : r
  }).concat([
    { key: "height", label: "Height", hint: "How much of the screen it covers, from the top; Omarchy's is 50%", type: "number", min: 0.3, max: 1, step: 0.05, unit: "%" },
    { key: "gaps", label: "Gaps between windows", hint: "Omarchy's scratchpad has none; unset: as other workspaces", type: "number", min: 0, max: 40, step: 1, unit: "px" },
    { key: "gaps_out", label: "Gaps to screen edges", hint: "Top and sides; Omarchy's scratchpad is flush; unset: as other workspaces", type: "number", min: 0, max: 60, step: 1, unit: "px" }
  ])
  // On All windows and Tiled: the gaps (Hyprland's, for tiled windows; the
  // scratchpad takes them too unless it sets its own).
  readonly property var gapRows: [
    { key: "gaps", label: "Gaps between windows", hint: "Tiled windows; Omarchy's are 5", type: "number", min: 0, max: 40, step: 1, unit: "px" },
    { key: "gaps_out", label: "Gaps to screen edges", hint: "Around the tiled windows; Omarchy's are 10", type: "number", min: 0, max: 60, step: 1, unit: "px" }
  ]
  // Terminal: Ghostty's effects (custom shaders), for every Ghostty window.
  readonly property var terminalRows: [
    { key: "terminal_trail", label: "Cursor trail", hint: "Ghostty: a fading streak follows the cursor when it jumps, like Kitty's", type: "bool", global: true },
    { key: "terminal_bloom", label: "Bloom", hint: "Ghostty: text and the cursor glow softly", type: "bool", global: true },
    { key: "terminal_bloom_strength", label: "Bloom strength", hint: "How strong the glow is; subtle is about 35%", type: "number", min: 0.05, max: 1, step: 0.05, unit: "%", global: true, needs: "terminal_bloom" },
    { key: "terminal_bloom_size", label: "Bloom size", hint: "How far the glow reaches; larger costs more GPU", type: "number", min: 2, max: 20, step: 1, unit: "px", global: true, needs: "terminal_bloom" }
  ]
  // On All windows: the titlebars of floating workspaces (Omarchy's), their
  // buttons and when they show. Showing them on hover of the whole bar, and
  // fading them, need a titlebars plugin with icon_hover_area and
  // icon_fade_ms (not Omarchy's yet): offered only with one.
  readonly property bool titlebarFades: shadow.titlebar_fades === true
  readonly property var titlebarRows: [
    { key: "titlebar_buttons", label: "Button style", hint: "Minimize, maximize and close: Omarchy's characters, or icons", type: "enum",
      options: ["omarchy", "outline", "thin", "bold", "circled", "circled-filled", "boxed", "boxed-filled", "traffic-lights", "traffic-lights-accent"], global: true },
    { key: "titlebar_side", label: "Buttons side", hint: "Omarchy's are on the right; on the left in the Mac's order", type: "enum", options: ["right", "left"], global: true },
    { key: "titlebar_button_size", label: "Button size", hint: "Omarchy's are 20", type: "number", min: 14, max: 40, step: 1, unit: "px", global: true },
    { key: "titlebar_height", label: "Titlebar height", hint: "Omarchy's is 30", type: "number", min: 20, max: 56, step: 1, unit: "px", global: true },
    { key: "titlebar_colour", label: "Titlebar colour", hint: "Unset: Omarchy's, made readable; background: the theme's, as the terminal; ⌫ back", type: "colour", global: true, unset: "Omarchy's" },
    { key: "titlebar_opacity", label: "Titlebar opacity", hint: "0 is clear, 100 solid; the title and buttons stay solid; unset: as the windows; ⌫ back", type: "number", min: 0, max: 1, step: 0.05, unit: "%", global: true,
      unset: "as windows (" + Math.round((shadow.titlebar_opacity_windows === undefined ? 1 : shadow.titlebar_opacity_windows) * 100) + "%)", start: shadow.titlebar_opacity_windows === undefined ? 1 : shadow.titlebar_opacity_windows },
    { key: "titlebar_browser", label: "Browsers match their tab strip", hint: "Chromium and its kin: the titlebar in their tab strip's colour", type: "bool", global: true },
    { key: "titlebar_padding", label: "Edge padding", hint: "Space between the bar's ends and its title and buttons; Omarchy's is 10", type: "number", min: 0, max: 40, step: 1, unit: "px", global: true },
    { key: "titlebar_icons", label: "Show buttons", hint: titlebarFades ? "Always, while the pointer is over a button, or anywhere on the titlebar" : "Always, or only while the pointer is over a button",
      type: "enum", options: titlebarFades ? ["always", "hover-buttons", "hover-bar"] : ["always", "hover-buttons"], global: true }
  ].concat(titlebarFades ? [
    { key: "titlebar_fade", label: "Fade", hint: "How long the buttons take to fade in and out on hover", type: "number", min: 0, max: 600, step: 50, unit: "ms", global: true }
  ] : [])
  // On All windows: a gradient border turning around each window.
  readonly property var borderAnimationRows: [
    { key: "border_animation", label: "Animate gradient", hint: "A gradient border (like Labra's) turns around each window", type: "enum",
      options: ["off", "slow", "medium", "fast"], global: true },
    { key: "border_animation_repeat", label: "Repeat", hint: "Loop: it keeps turning; once: one turn each time a window is focused", type: "enum",
      options: ["loop", "once"], global: true }
  ]
  readonly property var titlebarDefaults: ({ titlebar_buttons: "omarchy", titlebar_button_size: 20, titlebar_height: 30, titlebar_icons: "always", titlebar_fade: 0, titlebar_side: "right", titlebar_padding: 10, titlebar_colour: "", titlebar_browser: false, titlebar_opacity: null })
  readonly property var terminalDefaults: ({ terminal_trail: false, terminal_bloom: false, terminal_bloom_strength: 0.35, terminal_bloom_size: 6 })
  function terminalSet() {
    for (var k in terminalDefaults) if (shadow[k] !== undefined && shadow[k] !== terminalDefaults[k]) return true
    return false
  }
  // Mission Control: the backdrop behind its windows (Mac Mission Control plugin), 0 to 100.
  readonly property var missionRows: [
    { key: "mission_blur", label: "Blur", hint: "How blurred the wallpaper behind the windows is; 100 leaves no shapes", type: "number", min: 0, max: 100, step: 2, unit: "", global: true },
    { key: "mission_frost", label: "Frost", hint: "The pale, milky layer over the blur", type: "number", min: 0, max: 100, step: 2, unit: "", global: true },
    { key: "mission_dim", label: "Dim", hint: "The dark layer over that, so the windows stand out", type: "number", min: 0, max: 100, step: 2, unit: "", global: true }
  ]
  readonly property var missionDefaults: ({ mission_blur: 42, mission_frost: 12, mission_dim: 15 })
  function missionSet() {
    for (var k in missionDefaults) if (shadow[k] !== undefined && shadow[k] !== missionDefaults[k]) return true
    return false
  }
  // On All windows: how the Agent Sidebar plugin's windows open, saved through it.
  readonly property var agentRows: [
    { key: "open_as", label: "Agent opens as", hint: "Super + A and new sessions (Agent Sidebar plugin)", type: "enum",
      options: ["sidebar", "tiled", "floating", "popped", "docked"], agent: true }
  ]
  // On All windows, while themes have looks of their own: this one for all.
  readonly property var sharedRows: (themeLook || otherThemeLooks) && currentTheme !== "" ? [
    { key: "_shared", label: "Set all other themes to this style", hint: "Every theme uses " + themeLabel(currentTheme) + "'s look; their own custom looks are deleted", type: "action" }
  ] : []
  // Rows are grouped under headings, in this order (stable within a group).
  readonly property var sectionOrder: ["Bar", "Theme", "Border", "Look", "Glass", "Shadow", "Gaps", "Titlebar", "Size", "Sidebar", "Ghostty effects", "Backdrop", "New windows", "Themes"]
  function sectionOf(row) {
    var k = row.key
    if (row.islands) return "Bar"
    if (row.action) return "Themes"
    if (row.sidebar) return "Sidebar"
    if (k === "open_as") return "New windows"
    if (k.indexOf("terminal_") === 0) return "Ghostty effects"
    if (k.indexOf("mission_") === 0) return "Backdrop"
    if (row.glassy || k.indexOf("glass_") === 0) return "Glass"
    if (k.indexOf("titlebar_") === 0) return "Titlebar"
    if (k === "theme") return "Theme"
    if (k.indexOf("border") === 0) return "Border"
    if (k === "shadow" || k.indexOf("shadow_") === 0) return "Shadow"
    if (k === "gaps" || k === "gaps_out") return "Gaps"
    if (k === "height") return "Size"
    return "Look"
  }
  // A kind with values of its own (a dot beside its name in the list).
  function hasOwn(kind) {
    if (kind === "terminal") return terminalSet()
    if (kind === "mission") return missionSet()
    var k = kinds[kind] || {}
    for (var o in k) if (k[o] !== null && k[o] !== undefined) return true
    return false
  }
  readonly property var rows: {
    var list = rawRows.map(function(r, i) { return { r: r, i: i, s: root.sectionOrder.indexOf(root.sectionOf(r)) } })
    list.sort(function(a, b) { return a.s - b.s || a.i - b.i })
    return list.map(function(x) { return x.r })
  }
  readonly property var rawRows: tab === "all" ? options.concat(glassRows).concat(borderAnimationRows).concat(gapRows).concat(shadowRows).concat(titlebarRows).concat(openRows).concat(agentOptions !== null ? agentRows : []) : tab === "menus" ? menuRows : tab === "bar" ? barRows
    : tab === "terminal" ? terminalRows
    : tab === "mission" ? missionRows
    : tab === "scratchpad" ? scratchpadRows
    : tab === "tiled" ? options.concat(gapRows)
    : tab === "sidebars" && sidebarOptions !== null ? options.concat(sidebarRows) : options
  readonly property int count: rows.length + 1 // and the reset row
  // Whether the reset row has anything to do: an option set on this tab (on
  // All windows: on any tab, or the shadow look changed).
  readonly property bool resettable: {
    function set(kind) {
      var k = kinds[kind] || {}
      for (var o in k) if (k[o] !== null && k[o] !== undefined) return true
      return false
    }
    if (tab === "terminal") return terminalSet()
    if (tab === "mission") return missionSet()
    if (tab !== "all") return set(tab)
    for (var kind in kinds) if (set(kind)) return true
    if (terminalSet()) return true
    if (missionSet()) return true
    for (var gk in glassDefaults) if (shadow[gk] !== undefined && shadow[gk] !== glassDefaults[gk]) return true
    for (var t in titlebarDefaults) if (shadow[t] !== undefined && shadow[t] !== titlebarDefaults[t]) return true
    // How windows open isn't part of the look: the reset leaves it.
    return shadow.look !== undefined && (shadow.look !== "glow" || shadow.size !== 6 || shadow.opacity !== 0.2 || shadow.unfocused === false)
  }
  // The last row ↓ reaches: the reset row only when it can do something.
  readonly property int lastIndex: resettable ? rows.length : rows.length - 1

  function show(payload) {
    var p = JSON.parse(payload)
    monitor = String(p.monitor || "")
    kinds = p.kinds || {}
    present = p.present || {}
    palettes = p.palettes || {}
    unfocusedHex = p.unfocused || {}
    themes = Array.isArray(p.themes) ? p.themes : []
    currentTheme = String(p.current_theme || "")
    themeLook = p.theme_look === true
    dirty = p.dirty === true
    saveMenu = false
    typing = false
    otherThemeLooks = p.other_theme_looks === true
    confirmingShared = false
    omarchy = p.omarchy || {}
    shadow = p.shadow || {}
    sidebarOptions = p.sidebar && typeof p.sidebar === "object" ? p.sidebar : null
    agentOptions = p.agent && typeof p.agent === "object" ? p.agent : null
    tab = tabs.some(function(t) { return t.kind === p.tab }) ? p.tab : "all"
    index = Math.max(0, Math.min(Number(p.index) || 0, lastIndex))
    confirming = false
    open = true
    keys.forceActiveFocus()
  }

  // Omarchy's value, where nothing is set.
  function omarchyValue(key) {
    switch (key) {
    case "border": return true
    case "border_size": return omarchy.border_size
    case "rounding": return omarchy.rounding
    case "shadow": return false
    case "border_colour": case "border_colour_unfocused": return "theme"
    case "theme": return "current"
    case "gaps": return omarchy.gaps
    case "gaps_out": return omarchy.gaps_out
    case "height": return omarchy.height
    }
    return null
  }

  // A row's value on this tab, and where it comes from: "own", "floating" (a
  // popped-out window's, unless set), "tiled" (the scratchpad's), "all" or
  // "omarchy".
  function lookup(row) {
    if (row.action) return { value: null, from: "own" }
    if (row.islands) return { value: barId === "island-bar", from: "own" }
    if (row.glassy || row.key === "_glass") return { value: glassy, from: "own" }
    if (row.sidebar) return { value: sidebarOptions[row.key], from: "own" }
    if (row.agent) return { value: agentOptions[row.key], from: "own" }
    if (row.global) {
      var g = { shadow_look: shadow.look, shadow_size: shadow.size, shadow_opacity: shadow.opacity, shadow_unfocused: shadow.unfocused,
                open_as: shadow.open_as }[row.key]
      if (row.key.indexOf("terminal_") === 0 || row.key.indexOf("titlebar_") === 0 || row.key.indexOf("border_animation") === 0 || row.key.indexOf("mission_") === 0 || row.key.indexOf("glass_") === 0) g = shadow[row.key]
      // -1: as the windows (shown unset).
      if (row.key === "titlebar_opacity" && typeof g === "number" && g < 0) g = null
      return { value: g, from: "own" }
    }
    // A row another kind's value shows (a menus' rounding: tiled windows').
    var kind = row.follows || tab
    var own = (kinds[kind] || {})[row.key]
    if (own !== null && own !== undefined) return { value: own, from: row.follows ? row.follows : "own" }
    if (kind === "popped") {
      var fl = (kinds.floating || {})[row.key]
      if (fl !== null && fl !== undefined) return { value: fl, from: "floating" }
    }
    if (kind === "scratchpad") {
      var ti = (kinds.tiled || {})[row.key]
      if (ti !== null && ti !== undefined) return { value: ti, from: "tiled" }
    }
    // Unset, the bar's border is off, and its colour the theme's accent (as
    // the shell draws the islands' border).
    if (kind === "bar" && row.key !== "theme")
      return { value: row.key === "border" ? false : row.key === "border_colour" ? "accent" : undefined, from: "omarchy" }
    if (kind !== "all") {
      var all = (kinds.all || {})[row.key]
      if (all !== null && all !== undefined) return { value: all, from: "all" }
    }
    return { value: omarchyValue(row.key), from: "omarchy" }
  }

  function enabled(row) {
    return !row.needs || lookup({ key: row.needs, global: row.global }).value !== false && lookup({ key: row.needs, global: row.global }).value !== "off"
  }

  function themeLabel(slug) {
    for (var i = 0; i < themes.length; i++) {
      if (themes[i].slug === slug) return themes[i].label
    }
    return String(slug)
  }

  function colourOf(name) {
    for (var i = 0; i < colours.length; i++) {
      if (colours[i].name === name) return colours[i]
    }
    return null
  }

  function swatch(row) {
    var l = lookup(row), v = l.value
    if (row.unfocused && v === "theme") return unfocusedHex[tab] || ""
    // Unset, the focused border is the current theme's (whatever theme this
    // tab takes its colours from).
    if (row.key === "border_colour" && l.from === "omarchy" && shadow.theme_border) return shadow.theme_border
    var c = colourOf(v)
    if (!c && typeof v === "string" && /^#[0-9a-fA-F]{6}$/.test(v)) return v
    return c ? c.hex : ""
  }
  // Typing a colour of your own on a colour row: "#", six hex digits, Enter.
  property bool typing: false
  onIndexChanged: typing = false
  onTabChanged: typing = false
  property string typed: ""
  // The picker's colour: hue, saturation, brightness (0 to 1).
  property real pickH: 0
  property real pickS: 1
  property real pickV: 1
  function startTyping() {
    if (index >= rows.length || rows[index].type !== "colour" || !enabled(rows[index]) || rows[index].follows) return
    typing = true
    typed = ""
    // The picker starts at the row's colour.
    var hex = swatch(rows[index])
    if (hex) {
      var c = Qt.color(hex)
      pickH = Math.max(0, c.hsvHue)
      pickS = c.hsvSaturation
      pickV = c.hsvValue
      typed = String(hex).replace("#", "").substring(0, 6)
    }
  }

  // A highlight rounded more (Hyprland's rounding, up to a pill) keeps its
  // text further from its ends, so it never crowds the curve.
  // The card's padding: more as its corners round, so the title, save button
  // and hints keep clear of them.
  readonly property int cardPadding: Style.spacing.panelPadding + Math.round(Math.min(Style.cornerRadius, Style.space(40)) * 0.3)

  function inset(base, h) {
    return base + Math.round(Math.max(0, Math.min(Style.cornerRadius, h / 2) - Style.space(6)) * 0.5)
  }

  function shown(row) {
    if (row.type === "action") return confirmingShared ? "Press again" : ""
    var l = lookup(row), v = l.value, text
    if (row.type === "bool") text = v === true ? "On" : "Off"
    else if (row.type === "enum") text = row.labels && row.labels[v] ? row.labels[v] : String(v)
    else if (row.type === "colour") { var c = colourOf(v); text = c ? c.label : v && v !== "none" ? String(v) : (row.unset || "theme's") }
    else if (row.type === "theme") text = v === "current" ? "Omarchy's (" + themeLabel(currentTheme) + ")" : themeLabel(v)
    else if (typeof v !== "number" && row.unset) text = row.unset
    else if (typeof v !== "number") text = row.key.indexOf("opacity") === 0 || row.key === "background_opacity" ? "Omarchy's" : "theme's"
    else text = row.unit === "" ? String(Math.round(v)) : row.unit === "%" ? Math.round(v * 100) + "%" : row.unit === "°" ? Math.round(v) + "°" : Math.round(v) + " " + (row.unit || "px")
    if (row.follows && l.from === row.follows) text += "  · " + row.follows
    else if (l.from === "floating") text += "  · floating"
    else if (l.from === "tiled") text += "  · tiled"
    else if (l.from === "all") text += "  · all"
    else if (l.from === "omarchy" && tab !== "all" && !row.global) text += "  · Omarchy"
    return text
  }

  function luaValue(v) {
    if (v === null || v === undefined) return "nil"
    if (typeof v === "string") return "'" + v.replace(/[^A-Za-z0-9_.#-]/g, "") + "'"
    return String(v)
  }

  // One change at a time: each restyles windows, and arrows held down ask for
  // more a second than Hyprland gets through, which then lagged behind for
  // seconds. While one runs, only the newest value of each setting waits.
  property var queued: ({}) // "kind.key" -> the call
  property var queuedOrder: []
  function send(key, v, global) {
    var call = global ? "window_style.set('" + key + "', nil, " + luaValue(v) + ")"
                      : "window_style.set('" + tab + "', '" + key + "', " + luaValue(v) + ")"
    var id = (global ? "" : tab) + "." + key
    var q = Object.assign({}, queued)
    queuedOrder = queuedOrder.filter(function(i) { return i !== id }).concat([id])
    q[id] = call
    queued = q
    if (!sender.running) flush()
  }
  function flush() {
    if (queuedOrder.length === 0) return
    var calls = queuedOrder.map(function(id) { return queued[id] })
    queued = {}
    queuedOrder = []
    sender.command = ["hyprctl", "eval", calls.join("; ")]
    sender.running = true
  }
  Process {
    id: sender
    onExited: root.flush()
  }

  function store(key, v, global) {
    if (global) {
      var s = Object.assign({}, shadow)
      s[key.indexOf("terminal_") === 0 || key.indexOf("titlebar_") === 0 || key.indexOf("border_animation") === 0 || key.indexOf("mission_") === 0 || key.indexOf("glass_") === 0 ? key : { shadow_look: "look", shadow_size: "size", shadow_opacity: "opacity", shadow_unfocused: "unfocused",
          open_as: "open_as" }[key]] = v
      shadow = s
    } else {
      var k = Object.assign({}, kinds)
      k[tab] = Object.assign({}, k[tab] || {})
      k[tab][key] = v
      kinds = k
    }
    send(key, v, global)
    // A look change: from now on the theme's own (how windows open isn't one).
    dirty = true
    // Another theme: its colours to pick from (the panel opens again with them).
    if (key === "theme") refresh.restart()
  }

  // Saving reloads Hyprland, so only once the arrows rest.
  Timer {
    id: sidebarSave
    interval: 600
    onTriggered: {
      var args = []
      for (var k in root.sidebarPending) args.push("'" + k + "'", String(root.sidebarPending[k]))
      root.sidebarPending = {}
      if (args.length) Quickshell.execDetached(["hyprctl", "eval", "sidebar.save(" + args.join(", ") + ")"])
    }
  }

  Timer {
    id: refresh
    interval: 250
    onTriggered: Quickshell.execDetached(["hyprctl", "eval", "window_style.open('" + root.tab + "', " + root.index + ")"])
  }

  function change(row, step) {
    if (row.type === "action") {
      if (!confirmingShared) { confirmingShared = true; return }
      confirmingShared = false
      // After anything still waiting; then the panel opens again, the look
      // now every theme's.
      var q = Object.assign({}, queued)
      q["shared"] = "window_style.share_look(); window_style.open('all', " + index + ")"
      queued = q
      queuedOrder = queuedOrder.filter(function(id) { return id !== "shared" }).concat(["shared"])
      if (!sender.running) flush()
      return
    }
    if (!enabled(row) || row.follows) return
    var v = lookup(row).value
    if (row.type === "bool") {
      v = !(v === true)
    } else if (row.type === "enum") {
      var i = row.options.indexOf(String(v))
      v = row.options[((i < 0 ? 0 : i + step) + row.options.length) % row.options.length]
    } else if (row.type === "theme") {
      var list = ["current"].concat(themes.map(function(t) { return t.slug }))
      var n = list.indexOf(String(v))
      v = list[((n < 0 ? 0 : n + step) + list.length) % list.length]
    } else if (row.type === "colour") {
      var at = -1
      for (var j = 0; j < colours.length; j++) {
        if (colours[j].name === String(v)) at = j
      }
      v = colours[((at < 0 ? 0 : at + step) + colours.length) % colours.length].name
    } else {
      if (typeof v !== "number") v = row.start !== undefined ? row.start : row.unset ? row.max : row.key.indexOf("opacity") === 0 || row.key === "background_opacity" ? 1 : row.min
      else v = Math.min(row.max, Math.max(row.min, Math.round((v + step * row.step) / row.step) * row.step))
      v = Math.round(v * 1000) / 1000
    }
    if (row.glassy) {
      if (glassSwitch.running) return
      glassy = v
      glassSwitch.command = ["omarchy", "hyprland", "window", "transparency", v ? "glassy" : "transparent"]
      glassSwitch.running = true
      return
    }
    if (row.islands) {
      barId = v ? "island-bar" : "omarchy.bar"
      Quickshell.execDetached(["omarchy", "bar", "use", barId])
      return
    }
    if (row.agent) {
      var ag = Object.assign({}, agentOptions)
      ag[row.key] = v
      agentOptions = ag
      Quickshell.execDetached(["hyprctl", "eval", "agent_sidebar.set_open_as(" + luaValue(v) + ")"])
      return
    }
    if (row.sidebar) {
      var o = Object.assign({}, sidebarOptions)
      o[row.key] = v
      sidebarOptions = o
      var pend = Object.assign({}, sidebarPending)
      pend[row.key] = v
      sidebarPending = pend
      Quickshell.execDetached(["hyprctl", "eval", "sidebar.set_live('" + row.key + "', " + v + ")"])
      sidebarSave.restart()
      return
    }
    store(row.key, v, row.global)
  }

  // Back to all windows' value (or Omarchy's, on All windows).
  function clear(row) {
    // The titlebar's colour back to Omarchy's choice.
    if (row.key === "titlebar_colour") { store(row.key, "", true); return }
    // The titlebar's opacity back to the windows'.
    if (row.key === "titlebar_opacity") { store(row.key, -1, true); shadow = Object.assign({}, shadow, { titlebar_opacity: null }); return }
    if (row.action || row.islands || row.glassy || row.global || row.follows || row.sidebar || row.agent || lookup(row).from !== "own") return
    store(row.key, null, false)
  }

  function reset() {
    var k = Object.assign({}, kinds)
    if (tab === "all") {
      for (var name in k) k[name] = {}
      shadow = Object.assign({ look: "glow", size: 6, opacity: 0.2, unfocused: true, open_as: shadow.open_as, titlebar_fades: shadow.titlebar_fades }, terminalDefaults, titlebarDefaults, missionDefaults, glassDefaults)
    } else if (tab === "terminal") {
      shadow = Object.assign({}, shadow, terminalDefaults)
    } else if (tab === "mission") {
      shadow = Object.assign({}, shadow, missionDefaults)
    } else {
      k[tab] = {}
    }
    kinds = k
    dirty = true
    index = rows.length - 1
    // After anything still waiting, which the reset then undoes.
    var q = Object.assign({}, queued)
    q["reset"] = "window_style.reset('" + (tab === "all" ? "everything" : tab) + "')"
    queued = q
    queuedOrder = queuedOrder.filter(function(id) { return id !== "reset" }).concat(["reset"])
    if (!sender.running) flush()
    confirming = false
  }

  function activate(step) {
    if (index >= rows.length) {
      if (!resettable) return
      if (confirming) reset()
      else confirming = true
    } else {
      change(rows[index], step)
    }
  }

  function switchTab(step) {
    var i = 0
    for (var j = 0; j < tabs.length; j++) {
      if (tabs[j].kind === tab) i = j
    }
    tab = tabs[(i + step + tabs.length) % tabs.length].kind
    index = Math.min(index, lastIndex)
    confirming = false
    confirmingShared = false
  }

  IpcHandler {
    target: "window-style-panel"
    function open(payload: string): string { root.show(payload); return "ok" }
    function close(): string { root.open = false; return "ok" }
    // Omarchy's shell takes its rounding from Hyprland's, but reads it only
    // on a theme change; hypr/style.lua asks after setting it.
    function restyle(): string { Style.scheduleRefresh(); return "ok" }
    function state(): string { return (root.open ? "open " : "closed ") + root.tab + " " + root.index + " " + JSON.stringify(root.kinds[root.tab] || {}) }
  }

  PanelWindow {
    id: panel

    screen: {
      var screens = Quickshell.screens
      for (var i = 0; i < screens.length; i++) {
        if (screens[i].name === root.monitor) return screens[i]
      }
      return screens.length > 0 ? screens[0] : null
    }
    visible: root.open
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-window-style"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    readonly property int rowHeight: Math.max(Style.space(50), Style.font.body + Style.font.caption + Style.spacing.rowPaddingX * 2)

    Rectangle {
      anchors.fill: parent
      color: Commons.Color.menu.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card

      // A fixed window, as Lacquer's: the kinds listed on the left, the
      // chosen one's settings on the right, scrolling when they don't fit.
      width: Math.min(Style.space(880), panel.width - Style.gapsOut * 2)
      height: Math.min(Style.space(620), panel.height - Style.gapsOut * 2)
      anchors.centerIn: parent
      radius: Style.cornerRadius
      // As Omarchy's menus: their background, border and its width from
      // shell.toml's [menu] (the Window Style plugin's Menus tab).
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))
      clip: true

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keys
        anchors.fill: parent
        focus: true

        Keys.onPressed: function(event) {
          if (root.typing) {
            var t = event.text
            if (event.key === Qt.Key_Escape) root.typing = false
            else if (event.key === Qt.Key_Backspace) root.typed = root.typed.slice(0, -1)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              if (root.typed.length === 6) root.store(root.rows[root.index].key, "#" + root.typed.toLowerCase(), root.rows[root.index].global)
              root.typing = false
            } else if (/^[0-9a-fA-F]$/.test(t) && root.typed.length < 6) root.typed += t
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_NumberSign || event.text === "#") {
            root.startTyping()
            event.accepted = true
            return
          }
          if (root.saveMenu) {
            // The save choices: ←→ pick, Enter saves, Esc goes back.
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Right || event.key === Qt.Key_Tab) root.saveChoice = 1 - root.saveChoice
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) root.commit(root.saveChoice === 1)
            else if (event.key === Qt.Key_Escape) root.saveMenu = false
            event.accepted = true
            return
          }
          if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) {
            if (root.dirty) { root.saveMenu = true; root.saveChoice = 0 }
          } else if (event.key === Qt.Key_Escape) {
            if (root.confirming) root.confirming = false
            else if (root.confirmingShared) root.confirmingShared = false
            else root.dismiss()
          } else if (event.key === Qt.Key_Tab) {
            root.switchTab(1)
          } else if (event.key === Qt.Key_Backtab) {
            root.switchTab(-1)
          } else if (event.key === Qt.Key_Up) {
            root.index = Math.max(0, root.index - 1)
            root.confirming = false
            root.confirmingShared = false
          } else if (event.key === Qt.Key_Down) {
            root.index = Math.min(root.lastIndex, root.index + 1)
            root.confirmingShared = false
          } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            // Only changes a value: the reset row takes Enter, Space or a
            // click, so arrows held past the last row reset nothing.
            if (root.index < root.rows.length) root.activate(event.key === Qt.Key_Left ? -1 : 1)
          } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activate(1)
          } else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
            if (root.index < root.rows.length) root.clear(root.rows[root.index])
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        id: header
        anchors.left: parent.left
        anchors.right: saveRow.left
        anchors.rightMargin: Style.space(12)
        anchors.top: parent.top
        anchors.leftMargin: root.cardPadding
        anchors.topMargin: root.cardPadding
        spacing: Style.space(2)

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: "Window style"
          color: Commons.Color.menu.text
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.title
          font.weight: Font.Medium
        }

        // Whose look this is: changes are saved for the theme in use.
        Text {
          visible: root.currentTheme !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.dirty ? "Unsaved changes: save them (Ctrl + S), or close to undo them."
              : root.themeLook ? root.themeLabel(root.currentTheme) + "'s own look." : "The look all themes share."
          color: Commons.Color.menu.text
          opacity: 0.52
          font.family: Style.font.menuFamily
          font.pixelSize: Style.font.bodySmall
          elide: Text.ElideRight
        }
      }

      // Save: the icon, lit while something is unsaved; it opens the two
      // choices beside it.
      Row {
        id: saveRow
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.cardPadding
        spacing: Style.space(6)
        layoutDirection: Qt.RightToLeft

        Rectangle {
          width: Style.space(34)
          height: width
          radius: Style.cornerRadius
          color: root.dirty ? Commons.Color.menu.selectedBackground : saveMouse.containsMouse ? Util.alpha(Commons.Color.menu.text, 0.06) : "transparent"
          opacity: root.dirty ? 1 : 0.35

          OpticalGlyph {
            anchors.centerIn: parent
            width: Style.space(20)
            height: width
            paintedSize: Style.space(16)
            text: String.fromCodePoint(0xf0193) // content-save
            fontSize: Style.font.body
            color: root.dirty ? Commons.Color.menu.selectedText : Commons.Color.menu.text
          }

          MouseArea {
            id: saveMouse
            anchors.fill: parent
            hoverEnabled: true
            onClicked: if (root.dirty) { root.saveMenu = !root.saveMenu; root.saveChoice = 0 }
          }
        }

        Repeater {
          model: root.saveMenu ? ["Save for all themes", "Save for " + (root.currentTheme !== "" ? root.themeLabel(root.currentTheme) : "this theme")] : []

          delegate: Rectangle {
            required property string modelData
            required property int index
            // Drawn right to left: index 0 is "all themes" (choice 1).
            readonly property bool current: root.saveChoice === (index === 0 ? 1 : 0)
            width: choiceLabel.implicitWidth + Style.space(24)
            height: Style.space(34)
            radius: height / 2
            color: current ? Commons.Color.menu.selectedBackground : "transparent"
            border.color: Util.alpha(Commons.Color.menu.text, current ? 0 : 0.2)
            border.width: 1

            Text {
              id: choiceLabel
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: modelData
              color: parent.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.bodySmall
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              onEntered: root.saveChoice = index === 0 ? 1 : 0
              onClicked: root.commit(index === 0)
            }
          }
        }
      }

      Text {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: root.cardPadding
        textFormat: Text.PlainText
        text: root.tab === "terminal" || root.tab === "mission" ? "Tab next · ↑↓ choose · ←→ change · Enter on the last row · Ctrl+S save · Esc close"
            : root.typing ? "Pick a colour, or type six hex digits · Enter sets it · Esc closes"
            : "Tab next · ↑↓ choose · ←→ change" + (root.index < root.rows.length && root.rows[root.index].type === "colour" ? " · # own colour" : "") + " · ⌫ back to " + (root.tab === "all" ? "Omarchy's" : root.parentLook) + " · Ctrl+S save · Esc close"
        color: Commons.Color.menu.text
        opacity: 0.45
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.bodySmall
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
      }

      // The kinds: Tab / Shift + Tab, or a click.
      Column {
        id: nav
        anchors.left: parent.left
        anchors.top: header.bottom
        anchors.leftMargin: root.cardPadding
        anchors.topMargin: Style.space(18)
        width: Style.space(190)
        spacing: Style.space(2)

        Repeater {
          model: root.tabs

          delegate: Rectangle {
            required property var modelData
            readonly property bool current: modelData.kind === root.tab
            width: nav.width
            height: Math.max(Style.space(38), navLabel.implicitHeight + Style.space(16))
            radius: Style.cornerRadius
            color: current ? Commons.Color.menu.selectedBackground : navMouse.containsMouse ? Util.alpha(Commons.Color.menu.text, 0.06) : "transparent"

            OpticalGlyph {
              id: navIcon
              anchors.left: parent.left
              anchors.leftMargin: root.inset(Style.space(12), parent.height)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(20)
              height: width
              paintedSize: Style.space(16)
              text: root.kindIcons[modelData.kind] || ""
              fontSize: Style.font.body
              color: parent.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              opacity: parent.current ? 1 : 0.7
            }

            Text {
              id: navLabel
              anchors.left: navIcon.right
              anchors.leftMargin: Style.space(10)
              anchors.right: dot.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: modelData.label
              color: parent.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              font.weight: parent.current ? Font.Medium : Font.Normal
              elide: Text.ElideRight
            }

            // Values of its own on this kind.
            Rectangle {
              id: dot
              readonly property bool own: { root.kinds; root.shadow; return root.hasOwn(modelData.kind) }
              anchors.right: parent.right
              anchors.rightMargin: Style.space(14)
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              radius: width / 2
              visible: own
              color: parent.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              opacity: 0.6
            }

            MouseArea {
              id: navMouse
              anchors.fill: parent
              hoverEnabled: true
              onClicked: {
                root.tab = modelData.kind
                root.index = Math.min(root.index, root.lastIndex)
                root.confirming = false
                root.confirmingShared = false
              }
            }
          }
        }
      }

      Rectangle {
        id: divider
        anchors.left: nav.right
        anchors.leftMargin: Style.space(16)
        anchors.top: header.bottom
        anchors.topMargin: Style.space(18)
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(12)
        width: 1
        color: Util.alpha(Commons.Color.menu.text, 0.12)
      }

      Flickable {
        id: flick
        anchors.left: divider.right
        anchors.leftMargin: Style.space(16)
        anchors.right: parent.right
        anchors.rightMargin: root.cardPadding
        anchors.top: header.bottom
        anchors.topMargin: Style.space(12)
        anchors.bottom: footer.top
        anchors.bottomMargin: Style.space(12)
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // Keep the chosen row (and its heading, when it opens a group) in view.
        function ensureVisible() {
          var item = root.index < root.rows.length ? rowRepeater.itemAt(root.index) : resetRow
          if (!item) return
          var y = item.mapToItem(column, 0, 0).y
          var bottom = y + item.height
          if (root.index === 0) contentY = 0
          else if (y < contentY) contentY = y
          else if (bottom > contentY + height) contentY = Math.min(bottom - height, Math.max(0, contentHeight - height))
        }
        Connections {
          target: root
          function onIndexChanged() { Qt.callLater(flick.ensureVisible) }
          function onTabChanged() { flick.contentY = 0; Qt.callLater(flick.ensureVisible) }
          function onOpenChanged() { if (root.open) Qt.callLater(flick.ensureVisible) }
        }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(2)

          Repeater {
            id: rowRepeater
            model: root.rows

            delegate: Column {
              id: entry
              required property var modelData
              required property int index
              readonly property string section: root.sectionOf(modelData)
              readonly property bool opensSection: index === 0 || root.sectionOf(root.rows[index - 1]) !== section
              width: column.width

              // The group's heading, above its first row.
              Item {
                visible: entry.opensSection
                width: parent.width
                height: visible ? headingText.height : 0

                OpticalGlyph {
                  x: Style.space(14)
                  y: headingText.topPadding + (headingText.height - headingText.topPadding - headingText.bottomPadding - height) / 2
                  width: Style.space(16)
                  height: width
                  paintedSize: Style.space(13)
                  text: root.sectionIcons[entry.section] || ""
                  fontSize: Style.font.caption
                  color: Commons.Color.menu.text
                  opacity: 0.55
                }

              Text {
                id: headingText
                width: parent.width
                leftPadding: Style.space(38)
                topPadding: entry.index === 0 ? Style.space(4) : Style.space(18)
                bottomPadding: Style.space(6)
                textFormat: Text.PlainText
                text: entry.section.toUpperCase()
                color: Commons.Color.menu.text
                opacity: 0.45
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.caption
                font.weight: Font.Medium
                font.letterSpacing: Style.space(1)
              }
              }

              Rectangle {
                id: row
                readonly property var modelData: entry.modelData
                readonly property int index: entry.index
                readonly property bool current: index === root.index
                readonly property var source: { root.kinds; root.shadow; root.tab; return root.lookup(modelData) }

                width: column.width
                height: panel.rowHeight
                radius: Style.cornerRadius
                color: current ? Commons.Color.menu.selectedBackground : "transparent"
                opacity: root.enabled(modelData) ? 1 : 0.4

                Column {
                  anchors.left: parent.left
                  anchors.leftMargin: root.inset(Style.space(14), row.height)
                  anchors.right: value.left
                  anchors.rightMargin: Style.space(40)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: row.modelData.label
                    color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.body
                    font.weight: Font.Medium
                    elide: Text.ElideRight
                  }

                  Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: row.modelData.hint
                    color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                    opacity: 0.52
                    font.family: Style.font.menuFamily
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                  }
                }

                Rectangle {
                  z: 2
                  readonly property bool typingHere: root.typing && row.current
                  readonly property string hex: { root.kinds; root.tab; root.typed; if (typingHere) return root.typed.length === 6 ? "#" + root.typed : ""; return row.modelData.type === "colour" ? root.swatch(row.modelData) : "" }
                  // Colour rows always show a swatch; clicking it types a colour.
                  visible: hex !== "" || row.modelData.type === "colour"
                  anchors.right: value.left
                  anchors.rightMargin: Style.space(8)
                  anchors.verticalCenter: parent.verticalCenter
                  width: Style.space(18)
                  height: width
                  radius: width / 4
                  color: hex || "transparent"
                  border.color: Util.alpha(Commons.Color.menu.text, 0.3)
                  border.width: 1

                  MouseArea {
                    anchors.fill: parent
                    anchors.margins: -Style.space(4)
                    onClicked: {
                      root.index = row.index
                      root.startTyping()
                    }
                  }
                }

                Text {
                  id: value
                  anchors.right: parent.right
                  anchors.rightMargin: root.inset(Style.space(14), row.height)
                  anchors.verticalCenter: parent.verticalCenter
                  textFormat: Text.PlainText
                  text: { root.kinds; root.shadow; root.tab; root.confirmingShared; root.typed; if (root.typing && row.current) return "#" + root.typed + "▏"; var arrows = row.modelData.type !== "bool" && row.modelData.type !== "action" && !row.modelData.follows; return (arrows ? "‹  " : "") + root.shown(row.modelData) + (arrows ? "  ›" : "") }
                  color: row.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                  // Inherited: dimmed.
                  opacity: row.source.from === "own" ? 1 : 0.5
                  font.family: Style.font.menuFamily
                  font.pixelSize: Style.font.body
                }

                MouseArea {
                  anchors.fill: parent
                  onClicked: function(mouse) {
                    root.index = row.index
                    root.confirming = false
                    root.change(row.modelData, row.modelData.type !== "bool" && mouse.x < width / 2 ? -1 : 1)
                  }
                }
              }

              // The colour picker, under a colour row while typing a colour:
              // saturation and brightness (the square), hue (the strip).
              Item {
                id: picker
                readonly property bool shown: root.typing && root.index === entry.index
                visible: shown
                width: column.width
                height: shown ? Style.space(150) : 0
                readonly property color hueColour: Qt.hsva(root.pickH, 1, 1, 1)
                function apply(final) {
                  var c = Qt.hsva(root.pickH, root.pickS, root.pickV, 1)
                  root.typed = c.toString().substring(1, 7)
                  if (final) root.store(entry.modelData.key, "#" + root.typed, entry.modelData.global)
                }

                Rectangle {
                  id: sv
                  x: Style.space(14)
                  y: Style.space(8)
                  width: parent.width - Style.space(28) - hue.width - Style.space(12)
                  height: parent.height - Style.space(16)
                  radius: Style.cornerRadius
                  gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "white" }
                    GradientStop { position: 1; color: picker.hueColour }
                  }
                  Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    gradient: Gradient {
                      GradientStop { position: 0; color: "transparent" }
                      GradientStop { position: 1; color: "black" }
                    }
                  }
                  Rectangle {
                    width: Style.space(12)
                    height: width
                    radius: width / 2
                    x: root.pickS * sv.width - width / 2
                    y: (1 - root.pickV) * sv.height - height / 2
                    color: "transparent"
                    border.color: root.pickV > 0.5 ? "black" : "white"
                    border.width: 2
                  }
                  MouseArea {
                    anchors.fill: parent
                    function pick(m, final) {
                      root.pickS = Math.max(0, Math.min(1, m.x / width))
                      root.pickV = Math.max(0, Math.min(1, 1 - m.y / height))
                      picker.apply(final)
                    }
                    // The pane scrolls on a drag: not one that starts here.
                    preventStealing: true
                    onPressed: function(m) { pick(m, false) }
                    onPositionChanged: function(m) { if (pressed) pick(m, false) }
                    onReleased: function(m) { pick(m, true) }
                  }
                }

                Rectangle {
                  id: hue
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(14)
                  y: sv.y
                  width: Style.space(22)
                  height: sv.height
                  radius: Style.cornerRadius
                  gradient: Gradient {
                    GradientStop { position: 0.000; color: Qt.hsva(0.000, 1, 1, 1) }
                    GradientStop { position: 0.167; color: Qt.hsva(0.167, 1, 1, 1) }
                    GradientStop { position: 0.333; color: Qt.hsva(0.333, 1, 1, 1) }
                    GradientStop { position: 0.500; color: Qt.hsva(0.500, 1, 1, 1) }
                    GradientStop { position: 0.667; color: Qt.hsva(0.667, 1, 1, 1) }
                    GradientStop { position: 0.833; color: Qt.hsva(0.833, 1, 1, 1) }
                    GradientStop { position: 1.000; color: Qt.hsva(0.999, 1, 1, 1) }
                  }
                  Rectangle {
                    width: parent.width + Style.space(4)
                    x: -Style.space(2)
                    height: Style.space(4)
                    y: root.pickH * hue.height - height / 2
                    color: "white"
                    border.color: "black"
                    border.width: 1
                  }
                  MouseArea {
                    anchors.fill: parent
                    function pick(m, final) {
                      root.pickH = Math.max(0, Math.min(0.999, m.y / height))
                      picker.apply(final)
                    }
                    // The pane scrolls on a drag: not one that starts here.
                    preventStealing: true
                    onPressed: function(m) { pick(m, false) }
                    onPositionChanged: function(m) { if (pressed) pick(m, false) }
                    onReleased: function(m) { pick(m, true) }
                  }
                }
              }
            }
          }

          Rectangle {
            id: resetRow
            readonly property bool current: root.index === root.rows.length
            width: column.width
            height: Math.max(Style.space(40), Style.font.body + Style.spacing.rowPaddingX * 2) + Style.space(18)
            color: "transparent"
            // Nothing set here: nothing to reset.
            opacity: root.resettable ? 1 : 0.35

            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              height: parent.height - Style.space(18)
              radius: Style.cornerRadius
              color: resetRow.current ? Commons.Color.menu.selectedBackground : "transparent"

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(14)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.tab === "terminal" ? (!root.resettable ? "Nothing to reset: no effects" : root.confirming ? "Press again to turn every effect off" : "Turn every effect off")
                  : root.tab === "mission" ? (!root.resettable ? "Nothing to reset: the plugin's backdrop" : root.confirming ? "Press again to put the backdrop back" : "Back to the plugin's backdrop")
                  : !root.resettable ? (root.tab === "all" ? "Nothing to reset: Omarchy's look" : "Nothing to reset: " + root.parentLook + " look")
                    : root.confirming ? "Press again to reset " + (root.tab === "all" ? "every tab" : "this tab")
                                      : (root.tab === "all" ? "Reset everything to Omarchy's look" : "Reset this tab to " + root.parentLook)
                color: resetRow.current ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                font.family: Style.font.menuFamily
                font.pixelSize: Style.font.body
                font.weight: Font.Medium
              }
            }

            MouseArea {
              anchors.fill: parent
              onClicked: {
                if (!root.resettable) return
                root.index = root.rows.length
                root.activate(1)
              }
            }
          }
        }
      }
    }
  }
}

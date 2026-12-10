import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons

// The wallpaper frosted too (Glass on All windows): a blurred, softer copy of
// the wallpaper over Omarchy's own (layer Bottom, under every window), either
// always or while a window has focus. Omarchy's background is left alone;
// video wallpapers are not frosted (their frames are OWE's). hypr/style.lua
// sends the settings: `omarchy-shell -q window-style-frost set <mode> <0-100>`.
Item {
  id: root

  property string mode: "off" // "off", "focus" or "always"
  property int strength: 30
  readonly property bool active: mode === "focus" || mode === "always"

  // 0 to 100 → how small the wallpaper is blurred before it is scaled back
  // up, the blur's reach, its colour, and a faint pale haze over it.
  readonly property int shrink: Math.max(1, Math.round(1 + strength * 0.15))
  readonly property int blurMax: Math.round(8 + strength * 0.4)
  readonly property real saturation: 1 - strength * 0.004
  // A light theme's frost is brighter: a stronger pale haze.
  property bool light: false
  readonly property real haze: light ? 0.12 + strength * 0.003 : strength * 0.0012

  readonly property string link: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/current/background"
  property string wallpaper: ""
  property bool windowFocused: false

  // A click on the desktop clears the frost, as if the windows had lost focus.
  // The layer never takes keyboard focus for it: Hyprland handed the keyboard
  // to this full-screen layer on any click in a gap, and clicking the window
  // again didn't take it back (it was still Hyprland's active window), so
  // typing went nowhere until a layout or workspace switch (Dec 9). The next
  // focus change or switch brings the frost back.
  property bool desktopFocused: false
  function release() { desktopFocused = false }

  IpcHandler {
    target: "window-style-frost"
    function set(mode: string, strength: string, tone: string): string {
      root.mode = mode === "focus" || mode === "always" ? mode : "off"
      root.light = tone === "light"
      var n = parseInt(strength, 10)
      root.strength = isNaN(n) ? 30 : Math.max(0, Math.min(100, n))
      if (root.active) { root.refreshWallpaper(); if (!focusProbe.running) focusProbe.running = true }
      return "ok"
    }
  }

  function refreshWallpaper() { if (!readlinkProc.running) readlinkProc.running = true }

  Process {
    id: readlinkProc
    command: ["readlink", "-f", root.link]
    stdout: StdioCollector {
      onStreamFinished: {
        var path = String(text || "").trim()
        if (path && path !== root.wallpaper) root.wallpaper = path
      }
    }
  }

  // Theme and background switches repoint the link.
  Timer { interval: 3000; running: root.active; repeat: true; onTriggered: root.refreshWallpaper() }

  Process {
    id: focusProbe
    command: ["hyprctl", "activewindow", "-j"]
    stdout: StdioCollector {
      onStreamFinished: {
        try { root.windowFocused = !!JSON.parse(text || "{}").address } catch (e) { root.windowFocused = false }
      }
    }
  }

  Connections {
    target: Hyprland
    enabled: root.active
    function onRawEvent(event) {
      var name = event.name
      if (name === "activewindowv2") {
        var data = String(event.data || "").trim()
        root.windowFocused = data !== "" && data !== ","
        root.desktopFocused = false
      } else if (name === "workspacev2" || name === "focusedmonv2" || name === "activespecialv2"
                 || name === "activelayout" || name === "openwindow" || name === "changefloatingmode"
                 || name === "moveworkspacev2" || name === "movewindowv2") {
        if (root.desktopFocused) root.release()
        if (!focusProbe.running) focusProbe.running = true
      } else if (name === "closewindow") {
        if (!focusProbe.running) focusProbe.running = true
      }
    }
  }

  Variants {
    model: root.active ? Quickshell.screens : []

    PanelWindow {
      id: panel
      required property var modelData
      screen: modelData

      readonly property var monitor: Hyprland.monitorFor(modelData)
      readonly property bool frosted: root.wallpaper !== "" && !Util.isVideoPath(root.wallpaper)
        && (root.mode === "always"
            || (root.windowFocused && !root.desktopFocused && monitor && Hyprland.focusedMonitor === monitor))
      property real shown: frosted ? 1 : 0
      Behavior on shown { NumberAnimation { duration: Style.duration(260); easing.type: Easing.OutCubic } }

      // Unmapped while clear. Held a moment after a click so the second click
      // of a double-click lands here too.
      visible: shown > 0 || clickHold.running || root.desktopFocused
      color: "transparent"
      anchors { top: true; bottom: true; left: true; right: true }
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "omarchy-window-style-frost"
      WlrLayershell.layer: WlrLayer.Bottom
      // Never the keyboard's (see desktopFocused above).
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Timer { id: clickHold; interval: 600 }

      MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: { root.desktopFocused = true; clickHold.restart() }
        // Omarchy's desktop double-clicks: left = backgrounds, right = themes.
        onDoubleClicked: function(mouse) {
          var payload = JSON.stringify({ source: mouse.button === Qt.RightButton ? "themes" : "backgrounds" })
          Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.image-picker", payload])
        }
      }

      Item {
        anchors.fill: parent
        opacity: panel.shown

        Item {
          width: Math.ceil(parent.width / root.shrink)
          height: Math.ceil(parent.height / root.shrink)
          scale: root.shrink
          transformOrigin: Item.TopLeft
          Image {
            anchors.fill: parent
            source: root.wallpaper ? Util.fileUrl(root.wallpaper) : ""
            sourceSize.width: Math.max(320, Math.ceil(panel.width / root.shrink))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
              autoPaddingEnabled: false
              blurEnabled: true
              blur: 1
              blurMax: root.blurMax
              saturation: root.saturation - 1
            }
          }
        }
        Rectangle {
          anchors.fill: parent
          color: "white"
          opacity: root.haze
        }
      }
    }
  }
}

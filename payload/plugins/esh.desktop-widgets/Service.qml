pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import qs.Commons

// Glass widgets on the wallpaper, right edge: clock, Claude usage, calendar,
// weather, Codex usage and media. They sit on the bottom layer, under windows.
Item {
  id: root

  property date now: new Date()
  Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = new Date() }

  // ---- agent usage (Omarchy's agents state files) ----
  readonly property string usageDir: Quickshell.env("HOME") + "/.local/state/omarchy/agents/usage/"
  FileView { id: claudeFile; path: root.usageDir + "claude.json"; watchChanges: true; onFileChanged: reload() }
  FileView { id: codexFile; path: root.usageDir + "codex.json"; watchChanges: true; onFileChanged: reload() }
  function readUsage(view) {
    try { return JSON.parse(view.text()) } catch (e) { return null }
  }
  readonly property var claude: { claudeFile.text(); return readUsage(claudeFile) }
  readonly property var codex: { codexFile.text(); return readUsage(codexFile) }
  function limit(data, index) {
    var l = data && data.limits ? data.limits[index] : null
    return l ? Math.max(0, Math.min(1, Number(l.percent) || 0)) : -1
  }
  function untilReset(data, index) {
    var l = data && data.limits ? data.limits[index] : null
    if (!l || !l.resetsAt) return ""
    var ms = new Date(l.resetsAt).getTime() - root.now.getTime()
    if (isNaN(ms) || ms <= 0) return ""
    var h = Math.floor(ms / 3600000)
    return h >= 48 ? "resets " + Math.round(h / 24) + "d" : h >= 1 ? "resets " + h + "h" : "resets " + Math.max(1, Math.round(ms / 60000)) + "m"
  }

  // ---- weather (IP location, Open-Meteo, no keys) ----
  property real lat: 0
  property real lon: 0
  property string place: ""
  property bool located: false
  property var wx: null
  Process {
    id: geo
    command: ["curl", "-sf", "--max-time", "10", "--proto", "=https", "--max-filesize", "65536", "https://get.geojs.io/v1/ip/geo.json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var r = JSON.parse(text)
          var la = parseFloat(r.latitude), lo = parseFloat(r.longitude)
          if (isNaN(la) || isNaN(lo) || Math.abs(la) > 90 || Math.abs(lo) > 180) return
          root.lat = Math.round(la * 100) / 100
          root.lon = Math.round(lo * 100) / 100
          root.place = String(r.city || r.region || r.country || "").slice(0, 24)
          root.located = true
          forecast.running = true
        } catch (e) {}
      }
    }
  }
  Process {
    id: forecast
    command: ["curl", "-sf", "--max-time", "10", "--proto", "=https", "--max-filesize", "65536",
      "https://api.open-meteo.com/v1/forecast?latitude=" + root.lat + "&longitude=" + root.lon
      + "&current=temperature_2m,weather_code,is_day"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try {
          var c = JSON.parse(text).current
          root.wx = { t: Math.round(c.temperature_2m), code: c.weather_code, day: !!c.is_day }
        } catch (e) {}
      }
    }
  }
  Timer {
    interval: 30 * 60 * 1000; repeat: true; running: true; triggeredOnStart: true
    onTriggered: { if (root.located) forecast.running = true; else geo.running = true }
  }
  function wxText(code) {
    if (code === 0) return "Clear"
    if (code <= 2) return "Partly cloudy"
    if (code === 3) return "Cloudy"
    if (code === 45 || code === 48) return "Fog"
    if (code >= 51 && code <= 57) return "Drizzle"
    if (code >= 61 && code <= 67) return "Rain"
    if (code >= 71 && code <= 77) return "Snow"
    if (code >= 80 && code <= 82) return "Showers"
    if (code >= 85 && code <= 86) return "Snow showers"
    if (code >= 95) return "Thunderstorm"
    return ""
  }
  function wxGlyph(code, day) {
    if (code === 0) return day ? "󰖙" : "󰖔"
    if (code <= 2) return day ? "󰖕" : "󰼱"
    if (code === 3 || code === 45 || code === 48) return "󰖐"
    if (code >= 51 && code <= 67 || code >= 80 && code <= 82) return "󰖗"
    if (code >= 71 && code <= 77 || code >= 85 && code <= 86) return "󰖘"
    if (code >= 95) return "󰖓"
    return "󰖐"
  }

  // ---- media ----
  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property var player: {
    var list = players, first = null
    for (var i = 0; i < list.length; i++) {
      if (list[i].isPlaying) return list[i]
      if (!first) first = list[i]
    }
    return first
  }

  Variants {
    model: Quickshell.screens.length ? [Quickshell.screens[0]] : []

    PanelWindow {
      id: panel
      required property var modelData
      screen: modelData
      anchors { top: true; right: true }
      margins { top: 64; right: 16 }
      implicitWidth: grid.width
      implicitHeight: grid.height
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "esh-desktop-widgets"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      readonly property string font: Style.font.family
      readonly property color ink: Qt.rgba(1, 1, 1, 0.94)
      readonly property color dim: Qt.rgba(1, 1, 1, 0.6)

      Column {
        id: grid
        spacing: 10

        Row {
        spacing: 10

        // Clock
        Tile {
          Canvas {
            id: face
            anchors.centerIn: parent
            width: 90; height: 90
            Connections { target: root; function onNowChanged() { face.requestPaint() } }
            onPaint: {
              var ctx = getContext("2d"), r = width / 2
              ctx.reset()
              ctx.translate(r, r)
              ctx.strokeStyle = "rgba(255,255,255,0.55)"
              for (var i = 0; i < 12; i++) {
                ctx.save(); ctx.rotate(i * Math.PI / 6)
                ctx.lineWidth = i % 3 === 0 ? 2.4 : 1.2
                ctx.beginPath(); ctx.moveTo(0, -r + 2); ctx.lineTo(0, -r + (i % 3 === 0 ? 9 : 6)); ctx.stroke()
                ctx.restore()
              }
              var d = root.now
              var h = (d.getHours() % 12 + d.getMinutes() / 60) * Math.PI / 6
              var m = (d.getMinutes() + d.getSeconds() / 60) * Math.PI / 30
              var s = d.getSeconds() * Math.PI / 30
              function hand(a, len, w, col) {
                ctx.save(); ctx.rotate(a); ctx.strokeStyle = col; ctx.lineWidth = w; ctx.lineCap = "round"
                ctx.beginPath(); ctx.moveTo(0, 5); ctx.lineTo(0, -len); ctx.stroke(); ctx.restore()
              }
              hand(h, r * 0.5, 3.6, "rgba(255,255,255,0.96)")
              hand(m, r * 0.75, 2.6, "rgba(255,255,255,0.96)")
              hand(s, r * 0.8, 1.2, "#ff8a3d")
              ctx.fillStyle = "#ff8a3d"; ctx.beginPath(); ctx.arc(0, 0, 3, 0, Math.PI * 2); ctx.fill()
            }
          }
        }

        // Claude
        Tile {
          caption: "Claude"
          UsageBody { usage: root.claude; fontFamily: panel.font; reset: root.untilReset(root.claude, 1) }
        }

        }

        // Calendar
        Tile {
          cols: 2
          caption: root.now.toLocaleDateString(Qt.locale(), "MMMM")
          Row {
            anchors { left: parent.left; top: parent.top }
            spacing: 8
            Text {
              textFormat: Text.PlainText
              text: root.now.getDate()
              color: panel.ink; font.family: panel.font; font.pixelSize: 30; font.weight: Font.DemiBold
            }
            Text {
              anchors.baseline: undefined
              topPadding: 14
              textFormat: Text.PlainText
              text: root.now.toLocaleDateString(Qt.locale(), "dddd")
              color: panel.dim; font.family: panel.font; font.pixelSize: 11
            }
          }
          Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            spacing: 0
            Repeater {
              model: 7
              delegate: Column {
                id: dayCol
                required property int index
                readonly property date day: {
                  var d = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
                  var offset = (d.getDay() + 6) % 7
                  return new Date(d.getFullYear(), d.getMonth(), d.getDate() - offset + index)
                }
                readonly property bool today: day.getDate() === root.now.getDate() && day.getMonth() === root.now.getMonth()
                width: 218 / 7
                spacing: 3
                Text {
                  anchors.horizontalCenter: parent.horizontalCenter
                  textFormat: Text.PlainText
                  text: ["M", "T", "W", "T", "F", "S", "S"][dayCol.index]
                  color: panel.dim; font.family: panel.font; font.pixelSize: 10
                }
                Rectangle {
                  width: 24; height: 24; radius: 12; anchors.horizontalCenter: parent.horizontalCenter
                  color: dayCol.today ? "#3a7bff" : "transparent"
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: dayCol.day.getDate()
                    color: panel.ink; font.family: panel.font; font.pixelSize: 12
                    font.weight: dayCol.today ? Font.Bold : Font.Normal
                  }
                }
              }
            }
          }
        }

        Row {
        spacing: 10

        // Weather
        Tile {
          caption: root.place
          Text {
            anchors { left: parent.left; top: parent.top }
            textFormat: Text.PlainText
            text: root.wx ? root.wxGlyph(root.wx.code, root.wx.day) : "󰖐"
            color: panel.dim; font.family: "Symbols Nerd Font"; font.pixelSize: 22
          }
          Column {
            anchors { left: parent.left; bottom: parent.bottom }
            Text {
              textFormat: Text.PlainText
              text: root.wx ? root.wx.t + "°" : "–"
              color: panel.ink; font.family: panel.font; font.pixelSize: 32; font.weight: Font.DemiBold
            }
            Text {
              textFormat: Text.PlainText
              text: root.wx ? root.wxText(root.wx.code) : "Loading"
              color: panel.dim; font.family: panel.font; font.pixelSize: 11
            }
          }
        }

        // Codex
        Tile {
          caption: "Codex"
          UsageBody { usage: root.codex; fontFamily: panel.font; reset: root.untilReset(root.codex, 1) }
        }

        }

        // Media
        Tile {
          id: mediaTile
          cols: 2
          caption: root.player && root.player.isPlaying ? "playing" : (root.player ? "paused" : "")
          Rectangle {
            id: art
            width: 74; height: 74; radius: 14
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            color: Qt.rgba(1, 1, 1, 0.08)
            clip: true
            Image {
              anchors.fill: parent
              source: root.player ? (root.player.trackArtUrl || "") : ""
              fillMode: Image.PreserveAspectCrop
              visible: status === Image.Ready
            }
            Text {
              anchors.centerIn: parent
              visible: !root.player || !root.player.trackArtUrl
              textFormat: Text.PlainText
              text: "󰎆"; color: panel.dim; font.family: "Symbols Nerd Font"; font.pixelSize: 28
            }
          }
          Column {
            anchors { left: art.right; leftMargin: 14; right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 2
            Text {
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              text: root.player ? (root.player.trackTitle || "Unknown") : "Nothing playing"
              color: panel.ink; font.family: panel.font; font.pixelSize: 15; font.weight: Font.DemiBold
            }
            Text {
              width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
              text: root.player ? (root.player.trackArtist || "") : ""
              color: panel.dim; font.family: panel.font; font.pixelSize: 11
            }
            Row {
              spacing: 18
              topPadding: 6
              Repeater {
                model: [{ g: "󰒮", a: "prev" }, { g: "play", a: "toggle" }, { g: "󰒭", a: "next" }]
                delegate: Text {
                  id: btn
                  required property var modelData
                  textFormat: Text.PlainText
                  text: modelData.g === "play" ? (root.player && root.player.isPlaying ? "󰏤" : "󰐊") : modelData.g
                  color: panel.ink; font.family: "Symbols Nerd Font"; font.pixelSize: 20
                  MouseArea {
                    anchors.fill: parent; anchors.margins: -6
                    onClicked: {
                      var p = root.player
                      if (!p) return
                      if (btn.modelData.a === "prev") p.previous()
                      else if (btn.modelData.a === "next") p.next()
                      else p.togglePlaying()
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}

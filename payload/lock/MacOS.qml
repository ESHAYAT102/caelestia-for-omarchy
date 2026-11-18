// name: macOS
// description: A macOS style lock screen: big clock, user avatar and a pill password field
//
// Installed into ~/.config/omarchy/lock-designs by caelestia-mode and picked
// automatically in island mode. Blurred wallpaper, the date and a large clock
// on top, a translucent password pill below.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: true
  flashOnFail: false
  showPasswordToggle: false

  readonly property color ink: "#ffffff"
  // Closest thing to San Francisco that is installed.
  readonly property string face: {
    var want = ["SF Pro Display", "SF Pro Text", "Inter", "Helvetica Neue", "Noto Sans", "Roboto", "Cantarell"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }

  // ----- Wallpaper -----
  Rectangle { anchors.fill: parent; color: "#101014" }

  Image {
    id: wallpaper
    anchors.fill: parent
    source: lock.loadBackground ? lock.fileUrl(lock.backgroundPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    sourceSize.width: width
    sourceSize.height: height
  }

  MultiEffect {
    anchors.fill: wallpaper
    source: wallpaper
    autoPaddingEnabled: false
    blurEnabled: lock.loadBackground && wallpaper.status === Image.Ready
    blur: 1.0
    blurMax: 64
    blurMultiplier: 0.9
    saturation: 0.15
    brightness: -0.08
  }

  // Soft scrim so white text stays readable on bright wallpapers.
  Rectangle {
    anchors.fill: parent
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.28) }
      GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.10) }
      GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.35) }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  // ----- Status: battery, top right -----
  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: battery && battery.isLaptopBattery
  readonly property int batteryPercent: hasBattery ? Math.round(battery.percentage * (battery.percentage <= 1 ? 100 : 1)) : 0
  readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || !UPower.onBattery)

  Row {
    visible: false  // battery readout removed from the island lock screen
    anchors.top: parent.top
    anchors.right: parent.right
    anchors.topMargin: 18
    anchors.rightMargin: 26
    spacing: 8
    Text {
      anchors.verticalCenter: parent.verticalCenter
      text: lock.batteryPercent + "%"
      color: lock.ink
      opacity: 0.9
      font.family: lock.face
      font.pixelSize: 15
      font.weight: Font.Medium
    }
    Item {
      width: 28; height: 14
      anchors.verticalCenter: parent.verticalCenter
      Rectangle {
        width: 25; height: 13
        radius: 4
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.55)
        Rectangle {
          x: 2; y: 2
          height: parent.height - 4
          width: Math.max(2, (parent.width - 4) * lock.batteryPercent / 100)
          radius: 2
          color: lock.charging ? "#34c759" : (lock.batteryPercent <= 20 ? "#ff453a" : lock.ink)
        }
      }
      Rectangle {
        x: 26; y: 4
        width: 2; height: 5
        radius: 1
        color: Qt.rgba(1, 1, 1, 0.55)
      }
    }
  }

  // ----- Date and clock -----
  Column {
    id: clockBlock
    anchors.top: parent.top
    anchors.topMargin: Math.round(parent.height * 0.1)
    anchors.horizontalCenter: parent.horizontalCenter
    spacing: -4

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: Qt.formatDate(lock.now, "dddd, MMMM d")
      color: lock.ink
      opacity: 0.88
      font.family: lock.face
      font.pixelSize: Math.round(lock.height * 0.03)
      font.weight: Font.DemiBold
    }
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      text: {
        var h = lock.now.getHours()
        h = h % 12 === 0 ? 12 : h % 12
        var m = lock.now.getMinutes()
        var sec = lock.now.getSeconds()
        return h + ":" + (m < 10 ? "0" + m : m) + ":" + (sec < 10 ? "0" + sec : sec) + (lock.now.getHours() < 12 ? " AM" : " PM")
      }
      color: lock.ink
      opacity: 0.92
      font.family: lock.face
      font.pixelSize: Math.round(lock.height * 0.13)
      font.weight: Font.DemiBold
      font.features: { "tnum": 1 }
      style: Text.Raised
      styleColor: Qt.rgba(0, 0, 0, 0.12)
    }
  }

  // ----- Widgets: calendar, media, AI usage, system -----
  // Frosted tiles in the style of macOS 26 widgets: small (square) and medium
  // (two squares wide), rounded, translucent, hairline edge.
  readonly property real u: lock.height / 1080
  readonly property real tile: 176 * lock.u
  readonly property real gap: 14 * lock.u

  function untilText(iso) {  // "2h 14m", "3d 4h", "now"
    var ms = Date.parse(iso) - lock.now.getTime()
    if (isNaN(ms)) return ""
    if (ms <= 0) return "now"
    var m = Math.floor(ms / 60000), h = Math.floor(m / 60), d = Math.floor(h / 24)
    if (d > 0) return d + "d " + (h % 24) + "h"
    if (h > 0) return h + "h " + (m % 60) + "m"
    return m + "m"
  }
  function meterColor(f) { return f >= 0.85 ? "#ff6b6b" : (f >= 0.6 ? "#ffc857" : "#ffffff") }

  component Tile: Rectangle {
    property int span: 1          // 1 = small, 2 = medium
    property string label: ""
    property color labelColor: Qt.rgba(1, 1, 1, 0.62)
    default property alias content: body.data
    width: lock.tile * span + lock.gap * (span - 1)
    height: lock.tile
    radius: 22 * lock.u
    color: Qt.rgba(1, 1, 1, 0.16)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.24)
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.24) }
      GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.09) }
    }
    // Soft shadow beneath, like the real widgets.
    Rectangle {
      z: -1
      anchors.fill: parent; anchors.topMargin: 3 * lock.u; anchors.margins: -1
      radius: parent.radius + 1
      color: Qt.rgba(0, 0, 0, 0.14)
    }
    Text {
      x: 14 * lock.u; y: 12 * lock.u
      text: parent.label.toUpperCase()
      color: parent.labelColor
      font.family: lock.face
      font.pixelSize: 10.5 * lock.u
      font.weight: Font.Bold
      font.letterSpacing: 0.6
    }
    Item {
      id: body
      anchors.fill: parent
      anchors.margins: 14 * lock.u
      anchors.topMargin: 32 * lock.u
    }
  }

  // Usage records written by Omarchy's agents plugin.
  property var claudeUsage: ({})
  property var codexUsage: ({})
  FileView {
    id: claudeFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/agents/usage/claude.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { lock.claudeUsage = JSON.parse(claudeFile.text()) } catch (e) {} }
  }
  FileView {
    id: codexFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/agents/usage/codex.json"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
    onLoaded: { try { lock.codexUsage = JSON.parse(codexFile.text()) } catch (e) {} }
  }

  // CPU and memory, read from /proc every couple of seconds.
  property real cpuLoad: 0
  property real memUsed: 0
  property real memTotalGb: 0
  property real uptimeSec: 0
  property var cpuPrev: null
  FileView { id: statFile; path: "/proc/stat"; printErrors: false
    onLoaded: {
      var f = statFile.text().split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
      var idle = f[3] + (f[4] || 0), total = f.reduce(function(a, b) { return a + b }, 0)
      if (lock.cpuPrev) {
        var dt = total - lock.cpuPrev.total, di = idle - lock.cpuPrev.idle
        if (dt > 0) lock.cpuLoad = Math.max(0, Math.min(1, 1 - di / dt))
      }
      lock.cpuPrev = { total: total, idle: idle }
    } }
  FileView { id: memFile; path: "/proc/meminfo"; printErrors: false
    onLoaded: {
      var t = memFile.text(), tot = /MemTotal:\s+(\d+)/.exec(t), av = /MemAvailable:\s+(\d+)/.exec(t)
      if (tot && av) { lock.memTotalGb = tot[1] / 1048576; lock.memUsed = 1 - av[1] / tot[1] }
    } }
  FileView { id: upFile; path: "/proc/uptime"; printErrors: false
    onLoaded: lock.uptimeSec = parseFloat(upFile.text()) }
  Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true
    onTriggered: { statFile.reload(); memFile.reload(); upFile.reload() } }

  // Media: the first player that is playing, else the first one.
  readonly property var players: Mpris.players.values
  readonly property var player: {
    var ps = players
    for (var i = 0; i < ps.length; i++) if (ps[i].playbackState === MprisPlaybackState.Playing) return ps[i]
    return ps.length > 0 ? ps[0] : null
  }
  readonly property bool playing: !!player && player.playbackState === MprisPlaybackState.Playing
  Timer { interval: 1000; running: lock.playing; repeat: true
    onTriggered: if (lock.player) lock.player.positionChanged() }

  Row {
    id: widgetRow
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.top: parent.top
    anchors.topMargin: Math.round(parent.height * 0.36)
    spacing: lock.gap

    // ---- Calendar (small) ----
    Tile {
      label: Qt.formatDate(lock.now, "MMMM")
      labelColor: "#ff6b61"
      Item {
        anchors.fill: parent
        readonly property int firstDow: new Date(lock.now.getFullYear(), lock.now.getMonth(), 1).getDay()
        readonly property int days: new Date(lock.now.getFullYear(), lock.now.getMonth() + 1, 0).getDate()
        readonly property real cw: width / 7
        readonly property real ch: height / 7
        Repeater {
          model: ["S", "M", "T", "W", "T", "F", "S"]
          Text {
            x: index * parent.cw; width: parent.cw; height: parent.ch
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            text: modelData
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: lock.face; font.pixelSize: 9.5 * lock.u; font.weight: Font.Bold
          }
        }
        Repeater {
          model: 42
          Item {
            readonly property int day: index - parent.firstDow + 1
            readonly property bool valid: day >= 1 && day <= parent.days
            readonly property bool isToday: valid && day === lock.now.getDate()
            x: (index % 7) * parent.cw
            y: (1 + Math.floor(index / 7)) * parent.ch
            width: parent.cw; height: parent.ch
            visible: valid
            Rectangle {
              anchors.centerIn: parent
              width: Math.min(parent.width, parent.height) * 0.98; height: width; radius: width / 2
              color: "#ff5a4f"; visible: parent.isToday
            }
            Text {
              anchors.centerIn: parent
              text: parent.day
              color: "#ffffff"
              opacity: parent.isToday ? 1 : 0.92
              font.family: lock.face; font.pixelSize: 10.5 * lock.u
              font.weight: parent.isToday ? Font.Bold : Font.Medium
            }
          }
        }
      }
    }

    // ---- Media (medium) ----
    Tile {
      span: 2
      label: lock.player ? (lock.player.identity || "Now playing") : "Music"
      Item {
        anchors.fill: parent
        Rectangle {
          id: art
          width: parent.height; height: parent.height
          radius: 12 * lock.u
          color: Qt.rgba(1, 1, 1, 0.12)
          clip: true
          Image {
            anchors.fill: parent
            source: lock.player ? lock.player.trackArtUrl : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
          }
          Text {
            anchors.centerIn: parent; visible: !lock.player
            text: "♫"; color: Qt.rgba(1, 1, 1, 0.6); font.pixelSize: 40 * lock.u
          }
        }
        Column {
          anchors.left: art.right; anchors.leftMargin: 12 * lock.u
          anchors.right: parent.right
          anchors.top: parent.top
          spacing: 1
          Text {
            width: parent.width; elide: Text.ElideRight
            text: lock.player ? (lock.player.trackTitle || "Unknown") : "Not Playing"
            color: "#ffffff"
            font.family: lock.face; font.pixelSize: 14 * lock.u; font.weight: Font.DemiBold
          }
          Text {
            width: parent.width; elide: Text.ElideRight
            text: lock.player ? (lock.player.trackArtist || "") : ""
            color: Qt.rgba(1, 1, 1, 0.65)
            font.family: lock.face; font.pixelSize: 12 * lock.u
          }
        }
        Item {
          anchors.left: art.right; anchors.leftMargin: 12 * lock.u
          anchors.right: parent.right; anchors.bottom: parent.bottom
          height: 40 * lock.u
          visible: !!lock.player
          Rectangle {
            id: prog
            anchors.top: parent.top
            width: parent.width; height: 3 * lock.u; radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.25)
            Rectangle {
              height: parent.height; radius: parent.radius; color: "#ffffff"
              width: lock.player && lock.player.length > 0 ? parent.width * Math.min(1, lock.player.position / lock.player.length) : 0
            }
          }
          Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            spacing: 22 * lock.u
            Repeater {
              model: [
                { g: "⏮", act: "prev" },
                { g: lock.playing ? "⏸" : "▶", act: "toggle" },
                { g: "⏭", act: "next" }
              ]
              Canvas {
                width: 20 * lock.u; height: 20 * lock.u
                property string kind: modelData.act === "toggle" ? (lock.playing ? "pause" : "play") : modelData.act
                onKindChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                  var c = getContext("2d"); c.reset(); c.fillStyle = "#ffffff"
                  var w = width, h = height
                  function tri(x0, x1) { c.beginPath(); c.moveTo(x0, h * 0.18); c.lineTo(x1, h * 0.5); c.lineTo(x0, h * 0.82); c.closePath(); c.fill() }
                  if (kind === "pause") { c.fillRect(w * 0.2, h * 0.15, w * 0.2, h * 0.7); c.fillRect(w * 0.6, h * 0.15, w * 0.2, h * 0.7) }
                  else if (kind === "play") tri(w * 0.25, w * 0.85)
                  else if (kind === "next") { tri(w * 0.05, w * 0.5); tri(w * 0.5, w * 0.95) }
                  else { c.save(); c.translate(w, 0); c.scale(-1, 1); tri(w * 0.05, w * 0.5); tri(w * 0.5, w * 0.95); c.restore() }
                }
                MouseArea {
                  anchors.fill: parent; anchors.margins: -6
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (!lock.player) return
                    if (modelData.act === "prev") lock.player.previous()
                    else if (modelData.act === "next") lock.player.next()
                    else lock.player.togglePlaying()
                  }
                }
              }
            }
          }
        }
      }
    }

    // ---- AI usage (medium) ----
    Tile {
      span: 2
      label: "AI usage"
      Row {
        anchors.fill: parent
        spacing: 14 * lock.u
        Repeater {
          model: [
            { name: "Claude", color: "#ff9f6b", rec: lock.claudeUsage },
            { name: "Codex", color: "#8ab4ff", rec: lock.codexUsage }
          ]
          Column {
            width: (parent.width - 14 * lock.u) / 2
            spacing: 6 * lock.u
            readonly property var limits: modelData.rec && modelData.rec.limits ? modelData.rec.limits : []
            Row {
              spacing: 5 * lock.u
              Rectangle { width: 7 * lock.u; height: width; radius: width / 2; color: modelData.color; anchors.verticalCenter: parent.verticalCenter }
              Text {
                text: modelData.name
                color: "#ffffff"; font.family: lock.face; font.pixelSize: 13 * lock.u; font.weight: Font.DemiBold
              }
            }
            Repeater {
              model: parent.limits.slice(0, 2)
              Item {
                width: parent.width; height: 40 * lock.u
                Text {
                  text: modelData.label.indexOf("Week") === 0 ? "Week" : (modelData.label.indexOf("Session") === 0 || modelData.label.indexOf("5") === 0 ? "5 h" : modelData.label)
                  color: Qt.rgba(1, 1, 1, 0.65)
                  font.family: lock.face; font.pixelSize: 10.5 * lock.u
                }
                Text {
                  anchors.right: parent.right
                  text: Math.round(modelData.percent * 100) + "%"
                  color: "#ffffff"
                  font.family: lock.face; font.pixelSize: 10.5 * lock.u; font.weight: Font.DemiBold
                }
                Rectangle {
                  y: 17 * lock.u
                  width: parent.width; height: 5 * lock.u; radius: height / 2
                  color: Qt.rgba(1, 1, 1, 0.22)
                  Rectangle {
                    height: parent.height; radius: parent.radius
                    width: Math.max(parent.height, parent.width * Math.min(1, modelData.percent))
                    color: lock.meterColor(modelData.percent)
                  }
                }
                Text {
                  anchors.bottom: parent.bottom
                  text: "resets " + lock.untilText(modelData.resetsAt)
                  color: Qt.rgba(1, 1, 1, 0.5)
                  font.family: lock.face; font.pixelSize: 9 * lock.u
                }
              }
            }
            Text {
              visible: parent.limits.length === 0
              text: "No data yet"; color: Qt.rgba(1, 1, 1, 0.5)
              font.family: lock.face; font.pixelSize: 11 * lock.u
            }
          }
        }
      }
    }

    // ---- System (small) ----
    Tile {
      label: "System"
      Column {
        anchors.fill: parent
        spacing: 8 * lock.u
        Repeater {
          model: [
            { name: "CPU", value: lock.cpuLoad, text: Math.round(lock.cpuLoad * 100) + "%" },
            { name: "RAM", value: lock.memUsed, text: Math.round(lock.memUsed * 100) + "%" },
            { name: lock.charging ? "Charging" : "Battery", value: lock.batteryPercent / 100, text: lock.batteryPercent + "%", hide: !lock.hasBattery }
          ]
          Item {
            visible: !modelData.hide
            width: parent.width; height: 28 * lock.u
            Text { text: modelData.name; color: Qt.rgba(1, 1, 1, 0.65); font.family: lock.face; font.pixelSize: 10.5 * lock.u }
            Text { anchors.right: parent.right; text: modelData.text; color: "#ffffff"; font.family: lock.face; font.pixelSize: 10.5 * lock.u; font.weight: Font.DemiBold }
            Rectangle {
              anchors.bottom: parent.bottom
              width: parent.width; height: 5 * lock.u; radius: height / 2
              color: Qt.rgba(1, 1, 1, 0.22)
              Rectangle {
                height: parent.height; radius: parent.radius
                width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, modelData.value)))
                color: lock.meterColor(modelData.value)
                Behavior on width { NumberAnimation { duration: 400 } }
              }
            }
          }
        }
      }
    }
  }

  // ----- Password pill -----
  Column {
    id: loginBlock
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.round(parent.height * 0.14)
    spacing: 14

    // The pill.
    Item {
      id: pill
      anchors.horizontalCenter: parent.horizontalCenter
      width: 236
      height: 36

      transform: Translate { id: nudgePill }
      SequentialAnimation {
        id: shakePill
        NumberAnimation { target: nudgePill; property: "x"; from: 0; to: -10; duration: 45 }
        NumberAnimation { target: nudgePill; property: "x"; from: -10; to: 9; duration: 65 }
        NumberAnimation { target: nudgePill; property: "x"; from: 9; to: -5; duration: 55 }
        NumberAnimation { target: nudgePill; property: "x"; from: -5; to: 2; duration: 45 }
        NumberAnimation { target: nudgePill; property: "x"; from: 2; to: 0; duration: 40 }
      }
      Connections {
        target: lock
        function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shakePill.restart() }
      }

      Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.22)
        border.width: 1
        border.color: lock.errorState ? Qt.rgba(1, 0.35, 0.3, 0.8) : Qt.rgba(1, 1, 1, 0.28)
      }

      LockInput {
        id: field
        lock: lock
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 44
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignLeft
        color: lock.ink
        selectionColor: Qt.rgba(1, 1, 1, 0.35)
        selectedTextColor: lock.ink
        font.family: lock.face
        font.pixelSize: text.length > 0 ? 13 : 15
        font.letterSpacing: text.length > 0 ? 3 : 0
        cursorDelegate: Rectangle { width: 1.5; color: lock.ink; visible: field.cursorVisible }
      }

      Text {
        anchors.fill: field
        visible: field.text.length === 0
        text: lock.authenticatingPassword ? "Checking…" : "Enter Password"
        color: lock.ink
        opacity: 0.62
        font.family: lock.face
        font.pixelSize: 15
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
      }

      // Submit arrow, like macOS.
      Rectangle {
        id: go
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        width: 24; height: 24
        radius: 12
        color: Qt.rgba(1, 1, 1, 0.9)
        opacity: field.text.length > 0 && !lock.authenticatingPassword ? 1 : 0
        scale: opacity > 0 ? 1 : 0.7
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
        Text {
          anchors.centerIn: parent
          text: "→"
          color: "#222222"
          font.pixelSize: 15
          font.weight: Font.Bold
        }
        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: field.accepted()
        }
      }
    }

    // Status line: failure, or a hint about touch unlock.
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      height: 18
      text: lock.errorState ? lock.failureMessage
          : (lock.fingerprintConfigured ? "Touch ID or Enter Password" : "")
      color: lock.errorState ? "#ff8a80" : lock.ink
      opacity: lock.errorState ? 1 : 0.7
      font.family: lock.face
      font.pixelSize: 13
      font.weight: Font.Medium
      horizontalAlignment: Text.AlignHCenter
    }
  }
}

// name: Island
// description: Your notch, on the lock screen: the island grows with your password, a big stacked clock and what's playing
//
// caelestia original, made to sit with the Island notch. A black pill hangs
// from the top edge like the notch does; typing widens it with a dot per
// character, it spins while the password is checked and shakes red on a
// wrong one. Below, the wallpaper softly blurred, the date and a heavy stacked
// clock, and at the bottom a Now Playing card with the cover and controls.
import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: false
  flashOnFail: false
  showPasswordToggle: false

  readonly property real u: Math.min(width, height) / 100
  readonly property string face: {
    var want = ["SF Pro Display", "Adwaita Sans", "Inter", "Noto Sans"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }
  readonly property color acc: Color.accent || "#a78bfa"
  readonly property color errc: "#ff453a"
  readonly property int typed: lock.passwordText.length

  // ----- Wallpaper -----
  Rectangle { anchors.fill: parent; color: "#0b0b10" }
  Image {
    id: wallpaper
    anchors.fill: parent
    source: lock.loadBackground ? lock.fileUrl(lock.backgroundPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    sourceSize.width: width
    sourceSize.height: height
    visible: false
  }
  MultiEffect {
    anchors.fill: parent
    source: wallpaper
    autoPaddingEnabled: false
    blurEnabled: true
    blur: 0.35
    blurMax: 48
    brightness: -0.12
    saturation: 0.1
    opacity: wallpaper.status === Image.Ready ? 1 : 0
  }
  Rectangle {
    anchors.fill: parent
    gradient: Gradient {
      GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.35) }
      GradientStop { position: 0.45; color: Qt.rgba(0, 0, 0, 0.05) }
      GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.5) }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  // ----- The island -----
  LockInput {
    id: field
    lock: lock
    x: -1000
    width: 10; height: 10
    opacity: 0
    cursorDelegate: Item {}
  }

  Rectangle {
    id: island
    anchors.horizontalCenter: parent.horizontalCenter
    y: -radius
    readonly property real restW: 190
    readonly property real dotsW: 120 + Math.min(lock.typed, 20) * 16
    width: lock.authenticatingPassword ? 220
      : lock.errorState ? 300
      : lock.typed > 0 ? Math.max(restW, dotsW) : restW
    height: 38 + radius
    radius: 18
    color: "#000000"
    Behavior on width { SpringAnimation { spring: 4; damping: 0.32; mass: 0.8 } }

    transform: Translate { id: nudge }
    SequentialAnimation {
      id: shake
      NumberAnimation { target: nudge; property: "x"; from: 0; to: -16; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: -16; to: 13; duration: 70 }
      NumberAnimation { target: nudge; property: "x"; from: 13; to: -8; duration: 60 }
      NumberAnimation { target: nudge; property: "x"; from: -8; to: 4; duration: 50 }
      NumberAnimation { target: nudge; property: "x"; from: 4; to: 0; duration: 40 }
    }
    Connections {
      target: lock
      function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shake.restart() }
    }

    Item {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      height: 38

      // Leading: a padlock (red when wrong).
      Text {
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        text: lock.errorState ? "󰌾" : (lock.authenticatingPassword ? "󰌿" : "󰌾")
        color: lock.errorState ? lock.errc : "#ffffff"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 15
      }

      // Middle: what the island is saying.
      Text {
        anchors.centerIn: parent
        visible: lock.typed === 0 && !lock.authenticatingPassword
        text: lock.errorState ? "Wrong password" : "Locked"
        color: lock.errorState ? lock.errc : Qt.rgba(1, 1, 1, 0.85)
        font.family: lock.face
        font.pixelSize: 14
        font.weight: Font.DemiBold
      }
      Row {
        anchors.centerIn: parent
        spacing: 7
        visible: lock.typed > 0 && !lock.authenticatingPassword
        Repeater {
          model: Math.min(lock.typed, 20)
          delegate: Rectangle {
            width: 9; height: 9; radius: 4.5
            color: "#ffffff"
            scale: 0
            Component.onCompleted: scale = 1
            Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
          }
        }
      }
      // Checking: a small spinner.
      Item {
        anchors.centerIn: parent
        width: 18; height: 18
        visible: lock.authenticatingPassword
        Rectangle {
          anchors.fill: parent
          radius: 9
          color: "transparent"
          border.width: 2
          border.color: Qt.rgba(1, 1, 1, 0.2)
        }
        Rectangle {
          width: 6; height: 6; radius: 3
          color: lock.acc
          x: 9 - 3 + 7 * Math.cos(angle)
          y: 9 - 3 + 7 * Math.sin(angle)
          property real angle: 0
          NumberAnimation on angle { from: 0; to: Math.PI * 2; duration: 800; loops: Animation.Infinite; running: lock.authenticatingPassword }
        }
      }

      // Trailing: battery.
      Text {
        anchors.right: parent.right
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        visible: lock.hasBattery
        text: lock.batteryPercent + "%"
        color: lock.charging ? "#34c759" : (lock.batteryPercent <= 20 ? lock.errc : Qt.rgba(1, 1, 1, 0.85))
        font.family: lock.face
        font.pixelSize: 13
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
      }
    }
  }

  readonly property var battery: UPower.displayDevice
  readonly property bool hasBattery: !!battery && battery.isLaptopBattery
  readonly property int batteryPercent: hasBattery ? Math.round(battery.percentage * (battery.percentage <= 1 ? 100 : 1)) : 0
  readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || !UPower.onBattery)

  // ----- Date and stacked clock -----
  Column {
    anchors.horizontalCenter: parent.horizontalCenter
    y: Math.round(lock.height * 0.13)
    spacing: -Math.round(lock.u * 4.2)
    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      bottomPadding: Math.round(lock.u * 4.5)
      text: Qt.formatDate(lock.now, "dddd, d MMMM")
      color: Qt.rgba(1, 1, 1, 0.85)
      font.family: lock.face
      font.pixelSize: Math.round(lock.u * 2.4)
      font.weight: Font.DemiBold
    }
    Repeater {
      model: [lock.clock("HH").replace(/ ?[AP]M$/i, ""), Qt.formatDateTime(lock.now, "mm")]
      delegate: Text {
        required property string modelData
        anchors.horizontalCenter: parent.horizontalCenter
        text: modelData
        color: Qt.rgba(1, 1, 1, 0.92)
        renderType: Text.CurveRendering
        font.family: lock.face
        font.pixelSize: Math.round(lock.u * 21)
        font.weight: Font.Black
        font.letterSpacing: -Math.round(lock.u * 0.8)
        font.features: { "tnum": 1 }
        layer.enabled: true
        layer.effect: MultiEffect {
          shadowEnabled: true
          shadowColor: Qt.rgba(0, 0, 0, 0.35)
          shadowBlur: 0.8
          shadowVerticalOffset: 4
          shadowHorizontalOffset: 0
        }
      }
    }
  }

  // ----- Now Playing -----
  readonly property var player: {
    var list = Mpris.players.values
    var best = null
    for (var i = 0; i < list.length; i++) {
      var p = list[i]
      if (!p || !p.trackTitle) continue
      if (p.isPlaying) return p
      if (!best) best = p
    }
    return best
  }

  Rectangle {
    id: card
    visible: !!lock.player
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: Math.round(lock.u * 6)
    width: Math.round(lock.u * 42)
    height: 96
    radius: 26
    color: Qt.rgba(0.08, 0.08, 0.1, 0.55)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.08)

    Rectangle {
      id: art
      anchors.left: parent.left
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      width: 68; height: 68
      radius: 14
      color: Qt.rgba(1, 1, 1, 0.08)
      clip: true
      Image {
        anchors.fill: parent
        source: lock.player ? lock.player.trackArtUrl || "" : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 136; sourceSize.height: 136
        layer.enabled: true
        layer.effect: MultiEffect {
          maskEnabled: true
          maskSource: artMask
        }
      }
      Rectangle { id: artMask; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
      Text {
        anchors.centerIn: parent
        visible: !lock.player || !lock.player.trackArtUrl
        text: "󰎆"
        color: Qt.rgba(1, 1, 1, 0.6)
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 26
      }
    }

    Column {
      anchors.left: art.right
      anchors.leftMargin: 14
      anchors.right: controls.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      spacing: 3
      Text {
        width: parent.width
        text: lock.player ? lock.player.trackTitle : ""
        elide: Text.ElideRight
        color: "#ffffff"
        font.family: lock.face
        font.pixelSize: 16
        font.weight: Font.DemiBold
      }
      Text {
        width: parent.width
        text: lock.player ? (lock.player.trackArtist || lock.player.identity || "") : ""
        elide: Text.ElideRight
        color: Qt.rgba(1, 1, 1, 0.6)
        font.family: lock.face
        font.pixelSize: 14
      }
      // Progress.
      Rectangle {
        width: parent.width
        height: 4
        radius: 2
        color: Qt.rgba(1, 1, 1, 0.15)
        visible: lock.player && lock.player.length > 0
        Rectangle {
          height: parent.height
          radius: 2
          color: "#ffffff"
          width: lock.player && lock.player.length > 0
            ? parent.width * Math.min(1, lock.player.position / lock.player.length) : 0
        }
        // Position only updates when asked.
        Timer {
          interval: 1000; repeat: true
          running: !!lock.player && lock.player.isPlaying && lock.videoPlaying
          onTriggered: if (lock.player) lock.player.positionChanged()
        }
      }
    }

    Row {
      id: controls
      anchors.right: parent.right
      anchors.rightMargin: 16
      anchors.verticalCenter: parent.verticalCenter
      spacing: 6
      Repeater {
        model: [
          { glyph: "󰒮", act: "prev" },
          { glyph: lock.player && lock.player.isPlaying ? "󰏤" : "󰐊", act: "play" },
          { glyph: "󰒭", act: "next" }
        ]
        delegate: Item {
          required property var modelData
          width: 36; height: 36
          Text {
            anchors.centerIn: parent
            text: parent.modelData.glyph
            color: "#ffffff"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: parent.modelData.act === "play" ? 26 : 20
            scale: tap.pressed ? 0.85 : 1
            Behavior on scale { NumberAnimation { duration: 100 } }
          }
          MouseArea {
            id: tap
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
              var p = lock.player
              if (!p) return
              if (parent.modelData.act === "play") p.togglePlaying()
              else if (parent.modelData.act === "next") p.next()
              else p.previous()
              lock.forcePasswordFocus()
            }
          }
        }
      }
    }
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: card.visible ? card.top : parent.bottom
    anchors.bottomMargin: Math.round(lock.u * 2.4)
    text: lock.fingerprintConfigured ? "Touch the sensor or type your password" : "Type your password to unlock"
    color: Qt.rgba(1, 1, 1, 0.55)
    font.family: lock.face
    font.pixelSize: 14
    font.weight: Font.Medium
  }
}

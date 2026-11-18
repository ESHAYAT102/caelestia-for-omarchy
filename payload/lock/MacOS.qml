// name: macOS
// description: A macOS style lock screen: big clock, user avatar and a pill password field
//
// Installed into ~/.config/omarchy/lock-designs by caelestia-mode and picked
// automatically in island mode. Blurred wallpaper, the date and a large clock
// on top, a translucent password pill below.
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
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
    var want = ["SF Pro Display", "SF Pro Text", "Inter Display", "Inter", "Helvetica Neue", "Noto Sans", "Roboto", "Cantarell"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.displayFont
  }

  // The clock is set in a serif, like macOS Tahoe's lock screen (New York).
  readonly property string serifFace: {
    var want = ["New York", "Newsreader", "Noto Serif Display", "Noto Serif"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return lock.face
  }

  // ----- Wallpaper -----
  // Everything behind the clock; the liquid glass clock refracts this.
  Item {
    id: backdropStack
    anchors.fill: parent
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
  }

  ShaderEffectSource {
    id: backdropSrc
    sourceItem: backdropStack
    live: true
    visible: false
    width: lock.width
    height: lock.height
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
      text: Qt.formatDate(lock.now, "ddd MMM d")
      color: "#d9ecff"
      opacity: 0.9
      font.family: lock.serifFace
      font.pixelSize: Math.round(lock.height * 0.034)
      font.weight: Font.Bold
    }
    // The time, as liquid glass: the blurred wallpaper is refracted through
    // the digits (lens-like at the edges, a little colour dispersion), with a
    // bright rim lit from the top left, a milky body and a faint shadow
    // (macos-glass/glass.frag).
    Item {
      id: glassClock
      anchors.horizontalCenter: parent.horizontalCenter
      width: timeLabel.implicitWidth
      height: timeLabel.implicitHeight
      readonly property real pad: Math.round(lock.height * 0.04)
      property vector2d origin: Qt.vector2d(0, 0)
      function updateOrigin() {
        var p = glassFx.mapToItem(backdropStack, 0, 0)
        origin = Qt.vector2d(p.x, p.y)
      }
      onXChanged: updateOrigin()
      onWidthChanged: updateOrigin()
      Component.onCompleted: updateOrigin()
      Connections { target: lock; function onHeightChanged() { glassClock.updateOrigin() } function onWidthChanged() { glassClock.updateOrigin() } }

      Item {
        id: maskItem
        anchors.fill: parent
        anchors.margins: -glassClock.pad
        Text {
          id: timeLabel
          anchors.centerIn: parent
          text: {
            var h = lock.now.getHours()
            h = h % 12 === 0 ? 12 : h % 12
            var m = lock.now.getMinutes()
            var sec = lock.now.getSeconds()
            return h + ":" + (m < 10 ? "0" + m : m)
          }
          color: "white"
          font.family: lock.serifFace
          font.pixelSize: Math.round(lock.height * 0.15)
          font.weight: Font.Bold
        }
      }
      ShaderEffectSource { id: maskSrc; sourceItem: maskItem; hideSource: true; live: true; visible: false }
      ShaderEffect {
        id: glassFx
        anchors.fill: parent
        anchors.margins: -glassClock.pad
        property var mask: maskSrc
        property var backdrop: backdropSrc
        property vector2d size: Qt.vector2d(width, height)
        property real refract_px: lock.height * 0.007
        property real rim: 0.16
        property real tint: 0.42
        property vector2d origin: glassClock.origin
        property vector2d stage: Qt.vector2d(lock.width, lock.height)
        property real soft: lock.height * 0.0055
        fragmentShader: Qt.resolvedUrl("macos-glass/glass.frag.qsb")
        onWidthChanged: glassClock.updateOrigin()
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

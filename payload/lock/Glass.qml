// name: Glass
// description: Frosted tiles: the time, this month, what's playing, battery and your password
//
// caelestia original. The wallpaper sits blurred and darkened behind a grid of
// glass tiles: a large clock, a month calendar with today marked in the accent,
// Now Playing with the cover and controls, a battery ring, and a wide tile with
// your initial and the password.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import qs.Commons

DesignBase {
  id: lock
  inputItem: field
  shakeOnFail: true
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
  readonly property color errc: "#ff6b6b"
  readonly property real gap: Math.round(u * 1.6)
  readonly property real cell: Math.round(u * 17)

  // ----- Background -----
  Rectangle { anchors.fill: parent; color: "#0a0a0f" }
  Image {
    id: wallpaper
    anchors.fill: parent
    source: lock.loadBackground ? lock.fileUrl(lock.backgroundPath) : ""
    fillMode: Image.PreserveAspectCrop
    asynchronous: true
    cache: false
    sourceSize.width: width / 2
    sourceSize.height: height / 2
    visible: false
  }
  MultiEffect {
    anchors.fill: parent
    source: wallpaper
    autoPaddingEnabled: false
    blurEnabled: true
    blur: 1
    blurMax: 48
    brightness: -0.25
    saturation: 0.15
    opacity: wallpaper.status === Image.Ready ? 1 : 0
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    onClicked: { lock.wakeRequested(); lock.forcePasswordFocus() }
    onPositionChanged: lock.wakeRequested()
  }

  component Tile: Rectangle {
    radius: Math.round(lock.u * 2.6)
    color: Qt.rgba(1, 1, 1, 0.07)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.11)
    // A soft highlight along the top edge, like glass.
    Rectangle {
      anchors.fill: parent
      radius: parent.radius
      gradient: Gradient {
        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.06) }
        GradientStop { position: 0.4; color: "transparent" }
      }
    }
  }
  component Label: Text {
    color: Qt.rgba(1, 1, 1, 0.5)
    font.family: lock.face
    font.pixelSize: Math.round(lock.u * 1.2)
    font.weight: Font.DemiBold
    font.letterSpacing: 1.5
    font.capitalization: Font.AllUppercase
  }

  // The grid: 4 columns by 3 rows of `cell`.
  Item {
    id: grid
    width: lock.cell * 4 + lock.gap * 3
    height: lock.cell * 3 + lock.gap * 2
    anchors.centerIn: parent
    function cx(c) { return c * (lock.cell + lock.gap) }
    function span(n) { return n * lock.cell + (n - 1) * lock.gap }

    // ----- Clock (2x1) -----
    Tile {
      x: 0; y: 0
      width: grid.span(2); height: grid.span(1)
      Column {
        anchors.left: parent.left
        anchors.leftMargin: Math.round(lock.u * 2.4)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0
        Text {
          text: lock.greeting ? lock.greeting() : ""
          color: lock.acc
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.4)
          font.weight: Font.DemiBold
        }
        Text {
          text: lock.clock("HH:mm").replace(/ ?[AP]M$/i, "")
          color: "#ffffff"
          renderType: Text.CurveRendering
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 10.5)
          font.weight: Font.Bold
          font.letterSpacing: -Math.round(lock.u * 0.3)
          font.features: { "tnum": 1 }
        }
        Text {
          text: Qt.formatDate(lock.now, "dddd, d MMMM")
          color: Qt.rgba(1, 1, 1, 0.65)
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.8)
          font.weight: Font.Medium
        }
      }
    }

    // ----- Calendar (1x2) -----
    Tile {
      x: grid.cx(2); y: 0
      width: grid.span(2); height: grid.span(2)
      Column {
        anchors.fill: parent
        anchors.margins: Math.round(lock.u * 2.2)
        spacing: Math.round(lock.u * 1.2)
        Text {
          text: Qt.formatDate(lock.now, "MMMM")
          color: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 2.4)
          font.weight: Font.Bold
          Text {
            anchors.left: parent.right
            anchors.leftMargin: 8
            anchors.baseline: parent.baseline
            text: Qt.formatDate(lock.now, "yyyy")
            color: lock.acc
            font: parent.font
          }
        }
        Grid {
          id: month
          columns: 7
          readonly property real w: (parent.width) / 7
          readonly property int first: {
            var d = new Date(lock.now.getFullYear(), lock.now.getMonth(), 1).getDay()
            return (d + 6) % 7   // weeks start on Monday
          }
          readonly property int days: new Date(lock.now.getFullYear(), lock.now.getMonth() + 1, 0).getDate()
          Repeater {
            model: ["M", "T", "W", "T", "F", "S", "S"]
            delegate: Text {
              required property string modelData
              required property int index
              width: month.w; height: Math.round(lock.u * 3)
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              text: modelData
              color: Qt.rgba(1, 1, 1, index >= 5 ? 0.35 : 0.5)
              font.family: lock.face
              font.pixelSize: Math.round(lock.u * 1.25)
              font.weight: Font.DemiBold
            }
          }
          Repeater {
            model: month.first + month.days
            delegate: Item {
              required property int index
              readonly property int day: index - month.first + 1
              readonly property bool today: day === lock.now.getDate()
              width: month.w; height: Math.round(lock.u * 3.6)
              Rectangle {
                anchors.centerIn: parent
                width: Math.round(lock.u * 3.2); height: width; radius: width / 2
                color: lock.acc
                visible: parent.today
              }
              Text {
                anchors.centerIn: parent
                visible: parent.day > 0
                text: parent.day
                color: parent.today ? "#ffffff" : Qt.rgba(1, 1, 1, (index % 7) >= 5 ? 0.45 : 0.8)
                font.family: lock.face
                font.pixelSize: Math.round(lock.u * 1.45)
                font.weight: parent.today ? Font.Bold : Font.Medium
                font.features: { "tnum": 1 }
              }
            }
          }
        }
      }
    }

    // ----- Now Playing (1x1 + battery 1x1), or a bigger battery tile -----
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

    Tile {
      id: music
      x: 0; y: grid.cx(1)
      width: grid.span(1); height: grid.span(1)
      clip: true
      Image {
        id: cover
        anchors.fill: parent
        source: grid.player ? grid.player.trackArtUrl || "" : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: 320; sourceSize.height: 320
        visible: false
      }
      Rectangle { id: coverMask; anchors.fill: parent; radius: music.radius; visible: false; layer.enabled: true }
      MultiEffect {
        anchors.fill: parent
        source: cover
        maskEnabled: true
        maskSource: coverMask
        brightness: -0.35
        opacity: cover.status === Image.Ready ? 1 : 0
      }
      Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
          GradientStop { position: 0.35; color: "transparent" }
          GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.7) }
        }
      }
      Label {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: Math.round(lock.u * 1.6)
        text: grid.player ? "Now playing" : "Nothing playing"
        color: Qt.rgba(1, 1, 1, 0.7)
      }
      Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(lock.u * 1.6)
        spacing: 2
        visible: !!grid.player
        Text {
          width: parent.width
          text: grid.player ? grid.player.trackTitle : ""
          elide: Text.ElideRight
          color: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.6)
          font.weight: Font.Bold
        }
        Text {
          width: parent.width
          text: grid.player ? (grid.player.trackArtist || grid.player.identity || "") : ""
          elide: Text.ElideRight
          color: Qt.rgba(1, 1, 1, 0.65)
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.3)
        }
      }
      MouseArea {
        anchors.fill: parent
        enabled: !!grid.player
        cursorShape: Qt.PointingHandCursor
        onClicked: { if (grid.player) grid.player.togglePlaying(); lock.forcePasswordFocus() }
      }
      Text {
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Math.round(lock.u * 1.3)
        visible: !!grid.player
        text: grid.player && grid.player.isPlaying ? "󰏤" : "󰐊"
        color: "#ffffff"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: Math.round(lock.u * 2.2)
      }
    }

    // ----- Battery -----
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!battery && battery.isLaptopBattery
    readonly property int percent: hasBattery ? Math.round(battery.percentage * (battery.percentage <= 1 ? 100 : 1)) : 100
    readonly property bool charging: hasBattery && (battery.state === UPowerDeviceState.Charging || !UPower.onBattery)

    Tile {
      x: grid.cx(1); y: grid.cx(1)
      width: grid.span(1); height: grid.span(1)
      Label {
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.margins: Math.round(lock.u * 1.6)
        text: grid.hasBattery ? (grid.charging ? "Charging" : "Battery") : "Power"
      }
      Item {
        id: ring
        anchors.centerIn: parent
        anchors.verticalCenterOffset: Math.round(lock.u * 0.8)
        width: Math.round(lock.u * 9); height: width
        readonly property real r: width / 2 - stroke
        readonly property real stroke: Math.round(lock.u * 0.8)
        readonly property color tint: grid.charging ? "#34c759" : grid.percent <= 20 ? lock.errc : lock.acc
        Shape {
          anchors.fill: parent
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            strokeColor: Qt.rgba(1, 1, 1, 0.1)
            strokeWidth: ring.stroke
            fillColor: "transparent"
            PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.r; radiusY: ring.r; startAngle: 0; sweepAngle: 360 }
          }
          ShapePath {
            strokeColor: ring.tint
            strokeWidth: ring.stroke
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc { centerX: ring.width / 2; centerY: ring.height / 2; radiusX: ring.r; radiusY: ring.r; startAngle: -90; sweepAngle: 360 * grid.percent / 100 }
          }
        }
        Text {
          anchors.centerIn: parent
          text: grid.hasBattery ? grid.percent + "%" : "AC"
          color: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 2.2)
          font.weight: Font.Bold
          font.features: { "tnum": 1 }
        }
      }
    }

    // ----- Password (4x1) -----
    Tile {
      id: login
      x: 0; y: grid.cx(2)
      width: grid.span(4); height: grid.span(1)
      border.color: lock.errorState ? lock.withAlpha(lock.errc, 0.6)
        : field.activeFocus ? lock.withAlpha(lock.acc, 0.45) : Qt.rgba(1, 1, 1, 0.11)
      Behavior on border.color { ColorAnimation { duration: 200 } }

      transform: Translate { id: nudge }
      SequentialAnimation {
        id: shake
        NumberAnimation { target: nudge; property: "x"; from: 0; to: -14; duration: 45 }
        NumberAnimation { target: nudge; property: "x"; from: -14; to: 11; duration: 65 }
        NumberAnimation { target: nudge; property: "x"; from: 11; to: -6; duration: 55 }
        NumberAnimation { target: nudge; property: "x"; from: -6; to: 0; duration: 45 }
      }
      Connections {
        target: lock
        function onFailureMessageChanged() { if (lock.failureMessage.length > 0) shake.restart() }
      }

      // Avatar: the picture if there is one, else the initial.
      Rectangle {
        id: avatar
        anchors.left: parent.left
        anchors.leftMargin: Math.round(lock.u * 2.4)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(lock.u * 9); height: width; radius: width / 2
        color: lock.acc
        Text {
          anchors.centerIn: parent
          visible: !lock.hasAvatar
          text: lock.userInitial
          color: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 4)
          font.weight: Font.Bold
        }
        Image {
          id: face
          anchors.fill: parent
          visible: false
          source: lock.avatarUrl
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
        Rectangle { id: faceMask; anchors.fill: parent; radius: width / 2; visible: false; layer.enabled: true }
        MultiEffect {
          anchors.fill: parent
          source: face
          maskEnabled: true
          maskSource: faceMask
          visible: lock.hasAvatar && face.status === Image.Ready
        }
      }
      Column {
        anchors.left: avatar.right
        anchors.leftMargin: Math.round(lock.u * 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Math.round(lock.u * 0.4)
        Text {
          text: lock.userName
          color: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 2.6)
          font.weight: Font.Bold
        }
        Text {
          text: lock.errorState ? lock.failureMessage
            : lock.authenticatingPassword ? "Checking…"
            : "Locked on " + lock.hostName
          color: lock.errorState ? lock.errc : Qt.rgba(1, 1, 1, 0.55)
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.5)
        }
      }

      // The password pill.
      Rectangle {
        id: pill
        anchors.right: parent.right
        anchors.rightMargin: Math.round(lock.u * 2.4)
        anchors.verticalCenter: parent.verticalCenter
        width: Math.round(lock.u * 36)
        height: Math.round(lock.u * 5.4)
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.3)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)

        LockInput {
          id: field
          lock: lock
          anchors.fill: parent
          anchors.leftMargin: Math.round(lock.u * 2.2)
          anchors.rightMargin: Math.round(lock.u * 6)
          verticalAlignment: TextInput.AlignVCenter
          color: "#ffffff"
          selectionColor: lock.withAlpha(lock.acc, 0.5)
          selectedTextColor: "#ffffff"
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.7)
          font.letterSpacing: text.length > 0 ? 4 : 0
          cursorDelegate: Rectangle { width: 2; radius: 1; color: lock.acc; visible: field.cursorVisible }
        }
        Text {
          anchors.fill: field
          verticalAlignment: Text.AlignVCenter
          visible: field.text.length === 0
          text: "Password"
          color: Qt.rgba(1, 1, 1, 0.4)
          font.family: lock.face
          font.pixelSize: Math.round(lock.u * 1.7)
        }
        Rectangle {
          anchors.right: parent.right
          anchors.rightMargin: Math.round(lock.u * 0.7)
          anchors.verticalCenter: parent.verticalCenter
          width: parent.height - Math.round(lock.u * 1.4); height: width; radius: width / 2
          color: field.text.length > 0 ? lock.acc : Qt.rgba(1, 1, 1, 0.08)
          Behavior on color { ColorAnimation { duration: 160 } }
          Text {
            anchors.centerIn: parent
            text: lock.authenticatingPassword ? "…" : "→"
            color: "#ffffff"
            font.family: lock.face
            font.pixelSize: Math.round(lock.u * 2)
            font.weight: Font.Bold
          }
          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: field.accepted()
          }
        }
      }
    }
  }
}

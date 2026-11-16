import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "PolkitModel.js" as PolkitModel

Item {
  id: root

  property string fontFamily: Style.font.menuFamily
  // The island's face: Inter (or the closest installed) for the notch dialog.
  readonly property string uiFont: {
    var want = ["Inter", "SF Pro Display", "Noto Sans", "Roboto", "Cantarell"]
    var have = Qt.fontFamilies()
    for (var i = 0; i < want.length; i++) if (have.indexOf(want[i]) !== -1) return want[i]
    return fontFamily
  }
  // Bound to the central [polkit] section in shell.toml via Commons.Color.qml.
  property color accent: Commons.Color.polkit.accent
  property color background: Commons.Color.polkit.background
  property color foreground: Commons.Color.polkit.text
  property color border: Commons.Color.polkit.border
  property color borderError: Commons.Color.polkit.borderError
  property var borderSpec: Border.surfaceSpec("polkit", errorFlash ? "border-error" : "border", errorFlash ? borderError : border, Math.max(1, Style.space(2)), "border-alpha")
  property color scrim: Commons.Color.polkit.scrim
  readonly property int cornerRadius: Style.cornerRadius
  property int contentMargin: Style.spacing.panelPadding
  property int fieldHeight: Math.max(Style.space(42), Style.spacing.controlHeight)

  property bool closing: false
  property bool submitted: false
  property string currentMessage: ""
  property string currentPrompt: ""
  property string currentSupplementary: ""
  property bool responseRequired: false
  property bool responseVisible: false
  property bool failed: false
  property bool errorFlash: false
  // pam_fprintd appears in the polkit PAM stack (a sensor is enrolled).
  property bool fingerprintConfigured: false
  // Lid shut right now — the reader is physically unreachable, so we fall back
  // to the password even when a sensor is enrolled. Refreshed per request.
  property bool laptopClosed: false
  property int shakeOffset: 0

  readonly property bool dialogVisible: polkitAgent.isActive || closing
  // We show one method at a time. Fingerprint owns the dialog while PAM is
  // waiting on the reader (lid open, sensor enrolled); the moment PAM asks for
  // a password — including immediately when the lid is shut and the clamshell
  // gate skips pam_fprintd — we switch to the password field instead.
  readonly property bool fingerprintMode: fingerprintConfigured && !laptopClosed && dialogVisible && !responseRequired && !submitted && !errorFlash
  readonly property int cardHeight: panel.height > 0 ? Math.min(fieldHeight + contentMargin * 2, panel.height - Style.gapsOut * 2) : fieldHeight + contentMargin * 2
  // Password mode is a wide field; fingerprint mode collapses to a square that
  // just frames the centered sensor icon.
  readonly property int cardWidth: fingerprintMode ? cardHeight : Math.min(Style.space(312), Math.max(Style.space(260), panel.width - Style.gapsOut * 2))

  function authorizationLabel(message) {
    return message ? PolkitModel.authorizationLabel(message, I18n.t) : I18n.t("polkit.authenticationNeeded")
  }

  function loadPamConfig(raw) {
    fingerprintConfigured = PolkitModel.fingerprintConfiguredFromPamConfig(raw)
  }

  function refreshLidState() {
    if (!laptopClosedProc.running) laptopClosedProc.running = true
  }

  function resetSnapshot() {
    currentMessage = ""
    currentPrompt = ""
    currentSupplementary = ""
    responseRequired = false
    responseVisible = false
    failed = false
    errorFlash = false
    submitted = false
    passwordInput.text = ""
  }

  function syncFromFlow() {
    var flow = polkitAgent.flow
    if (!flow) return

    currentMessage = String(flow.message || "")
    currentPrompt = String(flow.inputPrompt || "")
    currentSupplementary = String(flow.supplementaryMessage || "")
    responseRequired = !!flow.isResponseRequired
    responseVisible = !!flow.responseVisible
    failed = !!flow.failed

    if (responseRequired) submitted = false
  }

  function beginFlow() {
    seq = seq + 1
    closeTimer.stop()
    closing = false
    submitted = false
    passwordInput.text = ""
    refreshLidState()
    syncFromFlow()
    Qt.callLater(refocus)
  }

  function refocus() {
    if (!dialogVisible) return
    // In fingerprint mode there is no field to type into — park focus on the
    // key catcher so Escape still cancels; otherwise focus the password field.
    if (fingerprintMode) keyCatcher.forceActiveFocus()
    else passwordInput.forceActiveFocus()
  }

  function submitResponse() {
    var flow = polkitAgent.flow
    if (!flow || !flow.isResponseRequired) return
    submitted = true
    errorFlash = false
    flow.submit(passwordInput.text)
    passwordInput.text = ""
    keyCatcher.forceActiveFocus()
  }

  function cancelRequest() {
    var flow = polkitAgent.flow
    passwordInput.text = ""
    submitted = false
    closing = true
    closeTimer.restart()
    if (flow) flow.cancelAuthenticationRequest()
  }

  function triggerFailureFeedback() {
    submitted = false
    errorFlash = true
    passwordInput.text = ""
    errorTimer.restart()
    shakeAnimation.restart()
    Qt.callLater(refocus)
  }

  Timer {
    id: closeTimer
    interval: 300
    repeat: false
    onTriggered: {
      closing = false
      resetSnapshot()
    }
  }

  Timer {
    id: errorTimer
    interval: 1200
    repeat: false
    onTriggered: root.errorFlash = false
  }

  SequentialAnimation {
    id: shakeAnimation
    NumberAnimation { target: root; property: "shakeOffset"; to: -8; duration: Style.duration(35); easing.type: Easing.OutQuad }
    NumberAnimation { target: root; property: "shakeOffset"; to: 8; duration: Style.duration(50); easing.type: Easing.InOutQuad }
    NumberAnimation { target: root; property: "shakeOffset"; to: 0; duration: Style.duration(55); easing.type: Easing.OutQuad }
  }
  FileView {
    path: "/etc/pam.d/polkit-1"
    watchChanges: true
    printErrors: false
    onLoaded: root.loadPamConfig(text())
    onLoadFailed: root.fingerprintConfigured = false
    onFileChanged: reload()
  }

  Process {
    id: laptopClosedProc
    command: ["bash", "-c", "omarchy-hw-laptop-closed && echo closed || echo open"]
    stdout: StdioCollector { id: laptopClosedOut; waitForEnd: true }
    onExited: root.laptopClosed = String(laptopClosedOut.text || "").trim() === "closed"
  }

  PolkitAgent {
    id: polkitAgent
    path: "/org/omarchy/PolkitAgent"

    onAuthenticationRequestStarted: root.beginFlow()
    onIsActiveChanged: {
      if (isActive) root.syncFromFlow()
      else if (!root.closing) root.resetSnapshot()
    }
    onIsRegisteredChanged: {
      if (isRegistered) console.log("omarchy polkit agent registered")
      else console.warn("omarchy polkit agent is not registered; another agent may be running")
    }
  }

  Connections {
    target: polkitAgent.flow

    function onIsResponseRequiredChanged() {
      root.syncFromFlow()
      if (!polkitAgent.flow || !polkitAgent.flow.isResponseRequired) passwordInput.text = ""
      Qt.callLater(root.refocus)
    }

    function onInputPromptChanged() { root.syncFromFlow() }
    function onResponseVisibleChanged() { root.syncFromFlow() }
    function onSupplementaryMessageChanged() { root.syncFromFlow() }
    function onFailedChanged() { root.syncFromFlow() }

    function onAuthenticationFailed() {
      root.syncFromFlow()
      root.triggerFailureFeedback()
    }

    function onAuthenticationSucceeded() {
      root.closing = true
      closeTimer.restart()
    }

    function onAuthenticationRequestCancelled() {
      root.closing = true
      closeTimer.restart()
    }
  }

  // ---- The island -----------------------------------------------------------
  // The dialog is drawn by Island (its polkit view, which the notch morphs
  // into) when it's running: this agent publishes what to show in a file under
  // the runtime directory (private to the user) and takes its answers from
  // another. Without an answer from Island within a moment, the notch-style
  // window below is shown instead, so the prompt is never lost.
  readonly property string bridgeDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/omarchy-polkit"
  property int seq: 0
  property bool islandAnswered: false
  property bool fallbackShown: false
  readonly property string stateJson: JSON.stringify({
    seq: seq,
    active: dialogVisible && !closing,
    label: authorizationLabel(currentMessage),
    fingerprint: fingerprintMode,
    submitted: submitted,
    error: errorFlash,
    responseRequired: responseRequired,
    responseVisible: responseVisible
  })
  onStateJsonChanged: stateFile.setText(stateJson + "\n")
  onDialogVisibleChanged: {
    if (dialogVisible) { islandAnswered = false; fallbackShown = false; fallbackTimer.restart() }
    else { fallbackTimer.stop(); fallbackShown = false }
  }
  Process { running: true; command: ["bash", "-c", 'umask 077; mkdir -p "$1"', "bash", root.bridgeDir] }
  FileView { id: stateFile; path: root.bridgeDir + "/state.json" }
  Timer {
    id: fallbackTimer
    interval: 900
    onTriggered: if (root.dialogVisible && !root.islandAnswered) root.fallbackShown = true
  }
  // The reply file may not exist yet when watching starts, which a file watch
  // doesn't see being created: look for answers while a dialog is up.
  Timer {
    interval: 120
    repeat: true
    running: root.dialogVisible
    onTriggered: replyFile.reload()
  }
  FileView {
    id: replyFile
    path: root.bridgeDir + "/reply.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var reply = null
      try { reply = JSON.parse(text()) } catch (e) { return }
      if (!reply || reply.seq !== root.seq) return
      if (reply.action === "ack") {
        root.islandAnswered = true
        root.fallbackShown = false
      } else if (reply.action === "submit" && root.dialogVisible && root.responseRequired && !root.submitted) {
        passwordInput.text = String(reply.password || "")
        root.submitResponse()
      } else if (reply.action === "cancel" && root.dialogVisible) {
        root.cancelRequest()
      }
      // Passwords are not left lying around.
      if (reply.action !== "ack") replyFile.setText("{}\n")
    }
  }

  // The dialog, as a notch: a black pill hanging from the top edge of the
  // screen, centered (the island's place), that drops in and lifts out.
  PanelWindow {
    id: panel
    Binding { target: panel.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
    Binding { target: panel.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

    visible: root.dialogVisible && root.fallbackShown
    anchors { top: true }
    implicitWidth: 410
    implicitHeight: 150
    color: "transparent"
    WlrLayershell.namespace: "omarchy-polkit"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    readonly property color ink: "#ffffff"
    readonly property color softInk: Qt.rgba(1, 1, 1, 0.55)
    readonly property color errorInk: Commons.Color.polkit.textError
    readonly property bool shown: root.dialogVisible && !root.closing

    Item {
      id: card
      width: parent.width
      height: parent.height
      // Slides down out of the top edge, shaking sideways on a wrong password.
      y: panel.shown ? 0 : -height
      opacity: panel.shown ? 1 : 0
      transform: Translate { x: root.shakeOffset }
      Behavior on y { NumberAnimation { duration: Style.duration(320); easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
      Behavior on opacity { NumberAnimation { duration: Style.duration(200) } }

      // Square at the top (it hangs from the edge), rounded at the bottom.
      Rectangle {
        anchors.fill: parent
        anchors.topMargin: -34
        radius: 34
        color: "#000000"
        border.width: 1
        border.color: root.errorFlash ? panel.errorInk : Qt.rgba(1, 1, 1, 0.08)
        Behavior on border.color { ColorAnimation { duration: 150 } }
      }

      MouseArea { anchors.fill: parent; onClicked: root.refocus() }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            root.cancelRequest()
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (root.responseRequired) root.submitResponse()
            event.accepted = true
          }
        }
      }

      ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        anchors.topMargin: 16
        anchors.bottomMargin: 18
        spacing: 14

        RowLayout {
          Layout.fillWidth: true
          spacing: 12

          Rectangle {
            Layout.preferredWidth: 42
            Layout.preferredHeight: 42
            radius: 21
            color: root.errorFlash ? Qt.rgba(1, 0.27, 0.23, 0.2) : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22)
            Behavior on color { ColorAnimation { duration: 150 } }
            Text {
              anchors.centerIn: parent
              text: root.fingerprintMode ? "\udb80\ude37" : "\uf023"
              color: root.errorFlash ? panel.errorInk : root.accent
              font.family: root.fontFamily
              font.pixelSize: 20
            }
          }

          Column {
            Layout.fillWidth: true
            spacing: 1
            Text {
              width: parent.width
              text: "Authentication required"
              color: panel.ink
              elide: Text.ElideRight
              font.family: root.uiFont
              font.pixelSize: 15
              font.weight: Font.DemiBold
            }
            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: root.authorizationLabel(root.currentMessage)
              color: panel.softInk
              elide: Text.ElideMiddle
              font.family: root.uiFont
              font.pixelSize: 12
            }
          }

          Rectangle {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            radius: 15
            color: cancelMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.1)
            Behavior on color { ColorAnimation { duration: 120 } }
            Text {
              anchors.centerIn: parent
              text: "\udb80\udd56"
              color: panel.ink
              font.family: root.fontFamily
              font.pixelSize: 14
            }
            MouseArea {
              id: cancelMouse
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.cancelRequest()
            }
          }
        }

        // The password pill (or, with a fingerprint sensor waiting, a hint).
        Rectangle {
          Layout.fillWidth: true
          Layout.preferredHeight: 44
          radius: 22
          color: Qt.rgba(1, 1, 1, 0.09)
          border.width: 1
          border.color: passwordInput.activeFocus && !root.errorFlash ? Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.7) : Qt.rgba(1, 1, 1, 0.06)
          Behavior on border.color { ColorAnimation { duration: 150 } }

          Text {
            anchors.centerIn: parent
            visible: root.fingerprintMode
            text: "Touch the sensor, or press Enter for your password"
            color: panel.softInk
            font.family: root.uiFont
            font.pixelSize: 13
          }

          Item {
            anchors.fill: parent
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            visible: !root.fingerprintMode

            TextInput {
              id: passwordInput
              anchors.fill: parent
              verticalAlignment: TextInput.AlignVCenter
              activeFocusOnPress: true
              clip: true
              selectionColor: Util.alpha(root.accent, 0.45)
              selectedTextColor: panel.ink
              font.family: root.uiFont
              font.pixelSize: 16
              echoMode: root.responseVisible ? TextInput.Normal : TextInput.Password
              passwordCharacter: "\u2022"
              color: root.errorFlash ? panel.errorInk : panel.ink
              cursorVisible: activeFocus && !root.submitted && !root.errorFlash
              readOnly: root.submitted || root.errorFlash
              enabled: root.dialogVisible
              onAccepted: root.submitResponse()
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                  root.cancelRequest()
                  event.accepted = true
                }
              }
            }

            Text {
              textFormat: Text.PlainText
              anchors.fill: parent
              verticalAlignment: Text.AlignVCenter
              text: root.errorFlash ? I18n.t("polkit.wrong") : (root.submitted ? I18n.t("polkit.checking") : I18n.t("polkit.enterPassword"))
              color: root.errorFlash ? panel.errorInk : panel.ink
              opacity: root.errorFlash ? 1 : 0.4
              font.family: root.uiFont
              font.pixelSize: 16
              elide: Text.ElideRight
              visible: passwordInput.text.length === 0
            }

            MouseArea {
              anchors.fill: parent
              acceptedButtons: Qt.LeftButton
              onClicked: passwordInput.forceActiveFocus()
            }
          }
        }
      }
    }
  }
}

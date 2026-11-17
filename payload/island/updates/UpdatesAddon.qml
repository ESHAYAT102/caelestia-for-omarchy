import QtQuick
import Quickshell.Io
import ".."

// Pending system updates (pacman, AUR, flatpak, mise), found with
// caelestia-check-updates a minute after the shell starts and then every two
// hours. A badge on the Control Center's update button shows the count, and a
// notification says so when there are more than the last time you were told.
// Installed into Island's addons/updates by caelestia-mode island.
Addon {
  id: updatesAddon

  property int count: 0
  property var rows: []
  property bool checked: false
  property int notified: 0

  function refresh() { if (!checker.running) checker.running = true }

  Timer { interval: 60 * 1000; running: true; onTriggered: updatesAddon.refresh() }
  Timer { interval: 2 * 60 * 60 * 1000; running: true; repeat: true; onTriggered: updatesAddon.refresh() }
  // After the update button: look again for a while, so the badge clears.
  Timer { id: afterUpdate; interval: 4 * 60 * 1000; repeat: true; property int left: 0
    onTriggered: { updatesAddon.refresh(); if (--left <= 0) stop() } }
  function updateStarted() { afterUpdate.left = 6; afterUpdate.restart() }

  // Any update, however it was started (the button, SUPER + U, a terminal),
  // writes to the pacman log, so look again shortly after it goes quiet.
  FileView {
    path: "/var/log/pacman.log"
    watchChanges: true
    printErrors: false
    onFileChanged: logQuiet.restart()
  }
  Timer { id: logQuiet; interval: 20 * 1000; onTriggered: updatesAddon.refresh() }

  Process {
    id: checker
    command: ["caelestia-check-updates"]
    stdout: StdioCollector {
      onStreamFinished: {
        var list = []
        try { list = JSON.parse(text) } catch (e) { return }
        updatesAddon.rows = list
        updatesAddon.count = list.length
        updatesAddon.checked = true
        if (list.length === 0) updatesAddon.notified = 0
        else if (list.length > updatesAddon.notified) {
          updatesAddon.notified = list.length
          // gdbus rather than notify-send: libnotify's is broken here.
          notifier.command = ["gdbus", "call", "--session", "--dest", "org.freedesktop.Notifications",
            "--object-path", "/org/freedesktop/Notifications", "--method", "org.freedesktop.Notifications.Notify",
            "Updates", "0", "software-update-available",
            list.length + (list.length === 1 ? " update" : " updates") + " available",
            "Press the update button in the Control Center.", "[]", "{}", "8000"]
          notifier.running = true
        }
      }
    }
  }
  Process { id: notifier }
}

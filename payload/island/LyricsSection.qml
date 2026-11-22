import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io

// Synced lyrics under the now-playing controls, as in Caelestia's dashboard: the line being sung is
// bright and centred, the rest dim and increasingly blurred above and below, scrolling with the song. Click a line to jump to it.
// Lyrics come from LRCLIB (lrclib.net, an open lyrics database) by artist, title, album and length;
// a song with only plain lyrics shows them unsynced. Installed into Island's views/player by
// caelestia-mode island; `view` is the PlayerView.
Item {
  id: section
  required property var view
  readonly property var theme: view.host.theme
  readonly property var mpris: view.mpris

  readonly property string artist: mpris ? String(mpris.trackArtist || "") : ""
  readonly property string title: mpris ? String(mpris.trackTitle || "") : ""
  readonly property string album: mpris ? String(mpris.trackAlbum || "") : ""
  readonly property int seconds: Math.round(view.length)
  readonly property string key: title === "" ? "" : artist + "|" + title + "|" + album + "|" + seconds

  // idle | loading | synced | plain | none
  property string state: "idle"
  property var lines: []          // [{ t: seconds, text }] (t is -1 for plain lyrics)
  property var cache: ({})
  property string fetching: ""
  readonly property bool synced: state === "synced"
  readonly property bool shown: key !== ""

  // The line being sung: the last one that has started.
  readonly property int current: {
    if (!synced) return -1
    var pos = view.position + 0.25, lo = 0, hi = lines.length - 1, at = -1
    while (lo <= hi) {
      var mid = (lo + hi) >> 1
      if (lines[mid].t <= pos) { at = mid; lo = mid + 1 } else hi = mid - 1
    }
    return at
  }

  visible: shown
  implicitHeight: shown ? bodyHeight + 34 : 0
  readonly property real bodyHeight: 156

  onKeyChanged: debounce.restart()
  Timer { id: debounce; interval: 350; onTriggered: section.load() }

  function load() {
    if (key === "") { state = "idle"; lines = []; return }
    if (cache[key]) { apply(cache[key]); return }
    state = "loading"
    lines = []
    fetching = key
    fetcher.running = false
    fetcher.command = ["bash", "-c",
      'curl -fsS --max-time 8 -A "caelestia-island-lyrics" -G https://lrclib.net/api/get ' +
      '--data-urlencode "artist_name=$1" --data-urlencode "track_name=$2" --data-urlencode "album_name=$3" --data-urlencode "duration=$4" 2>/dev/null ' +
      '|| curl -fsS --max-time 8 -A "caelestia-island-lyrics" -G https://lrclib.net/api/search --data-urlencode "q=$1 $2" 2>/dev/null',
      "_", artist, title, album, String(seconds)]
    fetcher.running = true
  }

  function parse(raw) {
    var result = { synced: [], plain: [] }
    var obj = null
    try { obj = JSON.parse(raw) } catch (e) { return result }
    if (Array.isArray(obj)) {   // a search: the first hit that has lyrics (synced ones first)
      var pick = null
      for (var i = 0; i < obj.length && !pick; i++) if (obj[i] && obj[i].syncedLyrics) pick = obj[i]
      for (var j = 0; j < obj.length && !pick; j++) if (obj[j] && obj[j].plainLyrics) pick = obj[j]
      obj = pick
    }
    if (!obj) return result
    if (obj.syncedLyrics) {
      String(obj.syncedLyrics).split("\n").forEach(function(l) {
        var m = /^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/.exec(l)
        if (m) result.synced.push({ t: Number(m[1]) * 60 + Number(m[2]), text: m[3] })
      })
    }
    if (!result.synced.length && obj.plainLyrics)
      String(obj.plainLyrics).split("\n").forEach(function(l) { result.plain.push({ t: -1, text: l }) })
    return result
  }

  function apply(entry) {
    if (entry.synced.length) { lines = entry.synced; state = "synced" }
    else if (entry.plain.length) { lines = entry.plain; state = "plain" }
    else { lines = []; state = "none" }
  }

  Process {
    id: fetcher
    stdout: StdioCollector {
      onStreamFinished: {
        var entry = section.parse(text)
        var k = section.fetching
        if (k === "") return
        var c = section.cache
        c[k] = entry
        section.cache = c
        if (k === section.key) section.apply(entry)
      }
    }
    onExited: function(code) { if (code !== 0 && section.fetching === section.key && section.state === "loading") section.state = "none" }
  }

  // ---- header ----
  Text {
    id: heading
    anchors.left: parent.left
    anchors.top: parent.top
    text: "Lyrics"
    color: Qt.rgba(1, 1, 1, 0.55)
    font.family: section.theme.textFontFamily
    font.pixelSize: section.theme.size.callout
    font.weight: Font.DemiBold
    font.letterSpacing: section.theme.tracking(section.theme.textFontFamily, section.theme.size.callout)
  }

  // ---- lines ----
  ListView {
    id: list
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: heading.bottom
    anchors.topMargin: 8
    height: section.bodyHeight
    clip: true
    visible: section.state === "synced" || section.state === "plain"
    model: section.lines
    interactive: section.state === "plain"
    boundsBehavior: Flickable.StopAtBounds
    spacing: 6
    cacheBuffer: 4000
    // Synced: the sung line glides to the middle of the box (see `follow`), easing out as it arrives.
    NumberAnimation { id: glide; target: list; property: "contentY"; duration: 620; easing.type: Easing.OutCubic }
    function target(index) {
      var it = list.itemAtIndex(index)
      if (!it) return -1
      var y = it.y + it.height / 2 - list.height / 2
      return Math.max(list.originY, Math.min(list.originY + list.contentHeight - list.height, y))
    }
    function follow(animated) {
      if (!section.synced || section.current < 0) { glide.stop(); return }
      var y = list.target(section.current)
      if (y < 0) { list.positionViewAtIndex(section.current, ListView.Center); return }
      glide.stop()
      if (!animated || !list.visible) { list.contentY = y; return }
      glide.from = list.contentY
      glide.to = y
      glide.start()
    }
    Connections {
      target: section
      function onCurrentChanged() { list.follow(true) }
    }
    onCountChanged: Qt.callLater(function() { list.follow(false) })
    onHeightChanged: Qt.callLater(function() { list.follow(false) })

    delegate: Item {
      required property var modelData
      required property int index
      width: list.width
      height: lineText.implicitHeight
      readonly property bool sung: section.synced && index === section.current
      // 0 for the sung line, growing with distance from it (synced lyrics only).
      property real blurAmount: section.synced && section.current >= 0 ? Math.min(0.8, Math.abs(index - section.current) * 0.28) : 0
      Behavior on blurAmount { NumberAnimation { duration: 280 } }
      Text {
        id: lineText
        layer.enabled: blurAmount > 0.01
        layer.smooth: true
        layer.effect: MultiEffect { blurEnabled: true; blurMax: 20; blur: blurAmount; autoPaddingEnabled: true }
        width: parent.width
        text: modelData.text === "" ? "♪" : modelData.text
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        color: "#ffffff"
        opacity: !section.synced ? 0.8 : sung ? 1 : Math.abs(index - section.current) === 1 ? 0.45 : 0.25
        Behavior on opacity { NumberAnimation { duration: 260 } }
        font.family: section.theme.textFontFamily
        font.pixelSize: section.synced ? section.theme.size.title3 + 1 : section.theme.size.body + 1
        font.weight: Font.DemiBold
        // Emphasis by scale, not size, so the lines never reflow while the list glides.
        transformOrigin: Item.Center
        scale: !section.synced || sung ? 1 : 0.86
        Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
      }
      MouseArea {
        anchors.fill: parent
        enabled: section.synced && section.view.canSeek
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: section.view.seekTo(modelData.t)
      }
    }

    // Soft edges where the lines run on.
    Rectangle {
      anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
      height: 34; z: 2
      gradient: Gradient {
        GradientStop { position: 0; color: section.theme.background }
        GradientStop { position: 1; color: "transparent" }
      }
    }
    Rectangle {
      anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
      height: 34; z: 2
      gradient: Gradient {
        GradientStop { position: 0; color: "transparent" }
        GradientStop { position: 1; color: section.theme.background }
      }
    }
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: list.verticalCenter
    visible: !list.visible
    text: section.state === "loading" ? "Loading…" : "No lyrics found"
    color: Qt.rgba(1, 1, 1, 0.45)
    font.family: section.theme.textFontFamily
    font.pixelSize: section.theme.size.body
  }
}

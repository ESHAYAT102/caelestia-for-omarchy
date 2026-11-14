import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

// Claude and Codex plan usage: the 5-hour and weekly windows, Claude on top
// and Codex underneath. Data comes from `caelestia-usage`.
Item {
    id: root

    property var usage: null
    property bool loading: false
    property double now: Date.now()

    implicitWidth: Tokens.sizes.dashboard.mediaTabWidth
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    function refresh(): void {
        if (fetcher.running)
            return;
        loading = true;
        fetcher.running = true;
    }

    function resetText(epoch: var): string {
        if (!epoch)
            return "";
        const secs = Math.max(0, Math.round(epoch - root.now / 1000));
        if (secs < 86400) {
            const h = Math.floor(secs / 3600);
            const m = Math.floor((secs % 3600) / 60);
            return qsTr("Resets in %1").arg(h > 0 ? `${h}h ${String(m).padStart(2, "0")}m` : `${m}m`);
        }
        return qsTr("Resets %1").arg(Qt.formatDateTime(new Date(epoch * 1000), "ddd h:mm AP"));
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }

    Process {
        id: fetcher

        command: ["caelestia-usage"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.usage = JSON.parse(text);
                    root.now = Date.now();
                } catch (error) {
                    root.usage = null;
                }
                root.loading = false;
            }
        }
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.large

        Provider {
            Layout.fillWidth: true

            name: qsTr("Claude")
            icon: "auto_awesome"
            accent: Colours.palette.m3tertiary
            info: root.usage?.claude ?? null
        }

        Provider {
            Layout.fillWidth: true

            name: qsTr("Codex")
            icon: "terminal"
            accent: Colours.palette.m3primary
            info: root.usage?.codex ?? null
        }
    }

    component Provider: ColumnLayout {
        id: provider

        required property string name
        required property string icon
        required property color accent
        required property var info

        spacing: Tokens.spacing.small

        RowLayout {
            Layout.leftMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: provider.icon
                color: provider.accent
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                text: provider.name
                font: Tokens.font.title.medium
                color: Colours.palette.m3onSurface
            }

            StyledText {
                visible: !!provider.info?.plan
                text: (p => p.charAt(0).toUpperCase() + p.slice(1).toLowerCase())(provider.info?.plan ?? "")
                font: Tokens.font.body.small
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        RowLayout {
            Layout.fillWidth: true
            // Same as the panel's own padding (root margins + view wrapper margins).
            spacing: Tokens.padding.large * 2

            UsageCard {
                Layout.fillWidth: true
                Layout.preferredWidth: 1

                label: qsTr("5 Hour")
                accent: provider.accent
                bucket: provider.info?.ok ? provider.info.session : null
                error: provider.info && !provider.info.ok ? provider.info.error : ""
                loading: root.loading && !provider.info
                stale: !!provider.info?.stale
            }

            UsageCard {
                Layout.fillWidth: true
                Layout.preferredWidth: 1

                label: qsTr("Weekly")
                accent: provider.accent
                bucket: provider.info?.ok ? provider.info.weekly : null
                error: provider.info && !provider.info.ok ? provider.info.error : ""
                loading: root.loading && !provider.info
                stale: !!provider.info?.stale
            }
        }
    }

    component UsageCard: StyledRect {
        id: card

        required property string label
        required property color accent
        property var bucket: null
        property string error: ""
        property bool loading: false
        property bool stale: false

        // The API reports how much is used; the tab shows how much is left.
        readonly property int remaining: bucket ? Math.min(100, Math.max(0, 100 - bucket.percent)) : 0
        readonly property real fraction: remaining / 100
        readonly property color tint: bucket && remaining <= 10 ? Colours.palette.m3error : accent

        color: Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.extraLarge

        implicitHeight: row.implicitHeight + Tokens.padding.large * 2

        RowLayout {
            id: row

            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            spacing: Tokens.spacing.large

            CircularProgress {
                id: ring

                Layout.alignment: Qt.AlignVCenter

                fgColour: card.tint
                value: card.fraction
                // Keep the arc's end pinned at 12 o'clock so it shrinks from its start.
                startAngle: -90 - Math.round(ring.clampedVal * 360)
                implicitSize: 76
                strokeWidth: Tokens.sizes.dashboard.resourceProgressThickness

                Behavior on clampedVal {
                    Anim {}
                }

                StyledText {
                    anchors.centerIn: parent
                    text: card.bucket ? `${card.remaining}%` : "--"
                    font: Tokens.font.title.medium
                    color: card.tint
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    text: card.label
                    font: Tokens.font.title.small
                    color: Colours.palette.m3onSurface
                }

                StyledText {
                    Layout.fillWidth: true
                    text: {
                        if (card.error)
                            return card.error;
                        if (card.loading)
                            return qsTr("Loading...");
                        if (!card.bucket)
                            return qsTr("No data");
                        const reset = root.resetText(card.bucket.resets_at);
                        return card.stale ? reset + qsTr(" (cached)") : reset;
                    }
                    wrapMode: Text.WordWrap
                    font: Tokens.font.body.small
                    color: card.error ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}

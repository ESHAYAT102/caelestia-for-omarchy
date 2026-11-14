import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import qs.components.misc
import qs.services
import qs.modules.nexus

Scope {
    id: root

    property bool launcherInterrupted
    property string launcherMode
    readonly property bool hasFullscreen: Hypr.focusedWorkspace?.toplevels.values.some(t => t.lastIpcObject.fullscreen > 1) ?? false

    Connections {
        function onLauncherChanged(): void {
            if (!target.launcher)
                root.launcherMode = "";
        }

        target: ShellState.forActive()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "nexus"
        description: "Open nexus"
        onPressed: WindowFactory.create()
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "showall"
        description: "Toggle launcher, dashboard and osd"
        onPressed: {
            const v = ShellState.forActive();
            v.launcher = v.dashboard = v.osd = v.utilities = !(v.launcher || v.dashboard || v.osd || v.utilities);
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "dashboard"
        description: "Toggle dashboard"
        onPressed: {
            const screenState = ShellState.forActive();
            screenState.dashboard = !screenState.dashboard;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "session"
        description: "Toggle session menu"
        onPressed: {
            const screenState = ShellState.forActive();
            screenState.session = !screenState.session;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcher"
        description: "Toggle launcher"
        onPressed: root.launcherInterrupted = false
        onReleased: {
            if (!root.launcherInterrupted) {
                const screenState = ShellState.forActive();
                screenState.launcher = !screenState.launcher;
            }
            root.launcherInterrupted = false;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "launcherInterrupt"
        description: "Interrupt launcher keybind"
        onPressed: root.launcherInterrupted = true
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "sidebar"
        description: "Toggle sidebar"
        onPressed: {
            const screenState = ShellState.forActive();
            screenState.sidebar = !screenState.sidebar;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "utilities"
        description: "Toggle utilities"
        onPressed: {
            const screenState = ShellState.forActive();
            screenState.utilities = !screenState.utilities;
        }
    }

    IpcHandler {
        function toggle(drawer: string): void {
            if (list().split("\n").includes(drawer)) {
                const screenState = ShellState.forActive();
                screenState[drawer] = !screenState[drawer];
            } else {
                console.warn(lc, `Drawer "${drawer}" does not exist`);
            }
        }

        function openDashboardTab(tab: string): void {
            const screenState = ShellState.forActive();
            const order = ["dashboard", "usage", "media", "performance", "weather"];
            const index = order.indexOf(tab);
            if (index < 0)
                return;
            if (screenState.dashboard && screenState.dashboardTab === index)
                screenState.dashboard = false;
            else {
                screenState.dashboardTab = index;
                screenState.dashboard = true;
            }
        }

        function toggleLauncherMode(text: string): string {
            const screenState = ShellState.forActive();
            const mode = text.trim();
            if (screenState.launcher && root.launcherMode === mode) {
                root.launcherMode = "";
                screenState.launcher = false;
                return "1";
            }
            root.launcherMode = mode;
            screenState.launcher = true;
            const search = ShellState.componentsForActive()?.find("launcherSearch");
            if (!search)
                return "0";
            search.text = text;
            search.forceActiveFocus();
            return "1";
        }

        function openLauncherMode(text: string): string {
            const screenState = ShellState.forActive();
            root.launcherMode = text.trim();
            screenState.launcher = true;
            const search = ShellState.componentsForActive()?.find("launcherSearch");
            if (!search)
                return "0";
            search.text = text;
            search.forceActiveFocus();
            return "1";
        }

        function togglePanel(panel: string): void {
            if (!["network", "bluetooth", "audio", "battery", "tailscale"].includes(panel))
                return;
            const components = ShellState.componentsForActive();
            const popouts = components?.panels?.popouts;
            if (!popouts)
                return;
            if (popouts.hasCurrent && popouts.currentName === panel) {
                popouts.close();
            } else {
                popouts.currentName = panel;
                popouts.currentCenter = components.rootWindow?.height ?? 0;
                popouts.hasCurrent = true;
            }
        }

        function list(): string {
            const screenState = ShellState.forActive();
            return Object.keys(screenState).filter(k => typeof screenState[k] === "boolean").join("\n");
        }

        function isOpen(drawer: string): string {
            const screenState = ShellState.forActive();
            if (typeof screenState[drawer] !== "boolean")
                return "unknown";
            return screenState[drawer] ? "1" : "0";
        }

        target: "drawers"
    }

    IpcHandler {
        function open(): void {
            WindowFactory.create();
        }

        target: "nexus"
    }

    IpcHandler {
        function info(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Info);
        }

        function success(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Success);
        }

        function warn(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Warning);
        }

        function error(title: string, message: string, icon: string): void {
            Toaster.toast(title, message, icon, Toast.Error);
        }

        target: "toaster"
    }

    LoggingCategory {
        id: lc

        name: "caelestia.qml.shortcuts"
        defaultLogLevel: LoggingCategory.Info
    }
}

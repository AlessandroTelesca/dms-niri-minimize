import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

// Bar widget listing the windows parked on niri's "minimized" workspace.
// Left click restores a window onto the currently focused workspace,
// middle click closes it. The pill hides itself when nothing is minimized.
PluginComponent {
    id: root

    layerNamespacePlugin: "niri-minimize"

    property string workspaceName: pluginData.workspaceName || "minimized"

    // firefox-keepalive parks its hidden window here too; its niri id is in this file.
    property string keepalivePath: pluginData.keepaliveFile || (Quickshell.env("XDG_RUNTIME_DIR") + "/firefox-keepalive/window-id")
    property int keepaliveId: -1

    readonly property var minimizedWorkspace: NiriService.allWorkspaces.find(ws => ws.name === root.workspaceName) || null

    readonly property var minimizedWindows: {
        const ws = root.minimizedWorkspace;
        if (!ws)
            return [];
        return (NiriService.windows || []).filter(w => w.workspace_id === ws.id && w.id !== root.keepaliveId);
    }

    FileView {
        id: keepaliveView
        path: root.keepalivePath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        // The file may be replaced via mv or vanish: besides watching, re-read on every niri window event (see Connections).
        onLoaded: {
            const id = parseInt(text().trim(), 10);
            root.keepaliveId = isNaN(id) ? -1 : id;
        }
        onLoadFailed: root.keepaliveId = -1
    }

    Connections {
        target: NiriService
        function onWindowsChanged() {
            keepaliveView.reload();
        }
    }

    readonly property bool hasWindows: minimizedWindows.length > 0

    onHasWindowsChanged: setVisibilityOverride(hasWindows)
    Component.onCompleted: setVisibilityOverride(hasWindows)

    function restoreWindow(windowId) {
        const target = NiriService.allWorkspaces.find(ws => ws.is_focused);
        // Looking at the minimized workspace itself: just focus the window there.
        if (target && target.name !== root.workspaceName) {
            NiriService.send({
                "Action": {
                    "MoveWindowToWorkspace": {
                        "window_id": windowId,
                        "reference": { "Id": target.id },
                        "focus": true
                    }
                }
            });
        }
        NiriService.focusWindow(windowId);
    }

    function closeWindow(windowId) {
        NiriService.send({
            "Action": {
                "CloseWindow": { "id": windowId }
            }
        });
    }

    function iconSource(appId) {
        if (!appId)
            return "";
        return Paths.getAppIcon(appId, DesktopEntries.heuristicLookup(appId));
    }

    function tooltipText(win) {
        const appName = Paths.getAppName(win.app_id || "", DesktopEntries.heuristicLookup(win.app_id || ""));
        const title = win.title || "(Unnamed)";
        return appName && appName !== title ? appName + " — " + title : title;
    }

    function showTooltip(item, text) {
        tooltipLoader.active = true;
        if (!tooltipLoader.item)
            return;
        const screen = root.parentScreen;
        if (root.isVertical) {
            const globalPos = item.mapToGlobal(item.width / 2, item.height / 2);
            const isLeft = root.axis?.edge === "left";
            const x = (screen ? screen.x : 0) + (isLeft ? (root.barThickness + root.barSpacing + Theme.spacingXS) : (screen.width - root.barThickness - root.barSpacing - Theme.spacingXS));
            tooltipLoader.item.show(text, x, globalPos.y - (screen ? screen.y : 0), screen, isLeft, !isLeft);
        } else {
            const globalPos = item.mapToGlobal(item.width / 2, item.height);
            const screenHeight = screen ? screen.height : Screen.height;
            const isBottom = root.axis?.edge === "bottom";
            const y = isBottom ? (screenHeight - root.barThickness - root.barSpacing - Theme.spacingXS - 35) : (root.barThickness + root.barSpacing + Theme.spacingXS);
            tooltipLoader.item.show(text, globalPos.x, y, screen, false, false);
        }
    }

    function hideTooltip() {
        if (tooltipLoader.item)
            tooltipLoader.item.hide();
        tooltipLoader.active = false;
    }

    Loader {
        id: tooltipLoader
        active: false
        sourceComponent: DankTooltip {}
    }

    Component {
        id: windowIconDelegate

        Item {
            id: cell

            required property var modelData

            readonly property int iconPx: root.iconSizeLarge
            readonly property string appId: modelData.app_id || ""

            implicitWidth: iconPx + 4
            implicitHeight: iconPx + 4

            IconImage {
                id: img
                anchors.centerIn: parent
                width: cell.iconPx
                height: cell.iconPx
                source: root.iconSource(cell.appId)
                smooth: true
                mipmap: true
                asynchronous: true
                visible: status === Image.Ready
                opacity: mouse.containsMouse ? 1.0 : 0.75
            }

            DankIcon {
                anchors.centerIn: parent
                visible: !img.visible
                size: cell.iconPx
                name: Paths.isSteamApp(cell.appId) ? "sports_esports" : "web_asset"
                color: Theme.widgetTextColor
                opacity: mouse.containsMouse ? 1.0 : 0.75
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: function (event) {
                    root.hideTooltip();
                    if (event.button === Qt.MiddleButton)
                        root.closeWindow(cell.modelData.id);
                    else
                        root.restoreWindow(cell.modelData.id);
                }
                onEntered: root.showTooltip(cell, root.tooltipText(cell.modelData))
                onExited: root.hideTooltip()
            }
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS
            Repeater {
                model: root.minimizedWindows
                delegate: windowIconDelegate
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS
            Repeater {
                model: root.minimizedWindows
                delegate: windowIconDelegate
            }
        }
    }
}

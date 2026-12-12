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
// Focusing a minimized window some other way (niri's alt-tab, the overview)
// also restores it onto the workspace that had focus before.
PluginComponent {
    id: root

    layerNamespacePlugin: "niri-minimize"

    property string workspaceName: pluginData.workspaceName || "minimized"

    // firefox-keepalive parks its hidden window here too; its niri id is in this file.
    property string keepalivePath: pluginData.keepaliveFile || (Quickshell.env("XDG_RUNTIME_DIR") + "/firefox-keepalive/window-id")
    property int keepaliveId: -1

    // Restore a minimized window when focus jumps to it from another workspace.
    property bool restoreOnFocus: pluginData.restoreOnFocus !== undefined ? !!pluginData.restoreOnFocus : true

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
            Qt.callLater(root.checkFocus);
        }
        function onFocusedWorkspaceIdChanged() {
            Qt.callLater(root.checkFocus);
        }
    }

    // Focus tracking, updated by checkFocus().
    property var lastOtherWorkspaceId: null   // last focused workspace that is not the minimized one
    property var lastShownOnMinimizedOutput: null   // what the minimized workspace's monitor showed before it
    property bool focusWasOnMinimized: false
    property int restoringId: -1

    // Alt-tab (and the overview) just focus the window, which drags you onto the
    // minimized workspace. Catch focus landing there from elsewhere and pull the window back.
    function checkFocus() {
        const minWs = root.minimizedWorkspace;
        if (!minWs)
            return;
        const focusedWs = NiriService.allWorkspaces.find(ws => ws.is_focused) || null;
        const win = (NiriService.windows || []).find(w => w.is_focused) || null;
        const onMin = !!focusedWs && focusedWs.id === minWs.id && !!win && win.workspace_id === minWs.id;

        if (root.restoringId !== -1 && !(win && win.id === root.restoringId && onMin))
            root.restoringId = -1;

        if (onMin && !root.focusWasOnMinimized && root.restoreOnFocus && win.id !== root.keepaliveId && win.id !== root.restoringId) {
            const target = NiriService.allWorkspaces.find(ws => ws.id === root.lastOtherWorkspaceId);
            if (target) {
                root.restoringId = win.id;
                // Put the minimized workspace's monitor back to what it showed before alt-tab switched it.
                const shown = NiriService.allWorkspaces.find(ws => ws.id === root.lastShownOnMinimizedOutput);
                if (shown && shown.output === minWs.output && target.output !== minWs.output)
                    NiriService.send({ "Action": { "FocusWorkspace": { "reference": { "Id": shown.id } } } });
                moveToWorkspace(win.id, target.id);
                return;
            }
        }

        root.focusWasOnMinimized = onMin;
        if (focusedWs && focusedWs.id !== minWs.id)
            root.lastOtherWorkspaceId = focusedWs.id;
        const shownNow = NiriService.allWorkspaces.find(ws => ws.output === minWs.output && ws.is_active);
        if (shownNow && shownNow.id !== minWs.id)
            root.lastShownOnMinimizedOutput = shownNow.id;
    }

    readonly property bool hasWindows: minimizedWindows.length > 0

    onHasWindowsChanged: setVisibilityOverride(hasWindows)
    Component.onCompleted: setVisibilityOverride(hasWindows)

    function restoreWindow(windowId) {
        const target = NiriService.allWorkspaces.find(ws => ws.is_focused);
        // Looking at the minimized workspace itself: just focus the window there.
        if (target && target.name !== root.workspaceName)
            moveToWorkspace(windowId, target.id);
        else
            NiriService.focusWindow(windowId);
    }

    function moveToWorkspace(windowId, workspaceId) {
        NiriService.send({
            "Action": {
                "MoveWindowToWorkspace": {
                    "window_id": windowId,
                    "reference": { "Id": workspaceId },
                    "focus": true
                }
            }
        });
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

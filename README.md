# dms-niri-minimize

A [DankMaterialShell](https://danklinux.com/) bar widget that gives [niri](https://github.com/YaLTeR/niri) a minimize feature.

niri has no minimize by design. This plugin fakes it: a keybinding parks the
focused window on a named workspace called `minimized`, and the widget shows
every window parked there as an icon in DankBar.

- **Left click** an icon: the window comes back to the workspace you are on and gets focus.
- **Middle click** an icon: closes the window.
- **Hover**: shows the app and window title.
- **Alt-tab** (or the overview) to a minimized window: instead of dragging you
  to the `minimized` workspace, the window comes back to the workspace you were on.
  Turn this off with the `restoreOnFocus` plugin setting (`false`).
- The pill hides itself when nothing is minimized.
- Windows of [firefox-keepalive](https://github.com/AlessandroTelesca/firefox-keepalive) are not shown: the id in `$XDG_RUNTIME_DIR/firefox-keepalive/window-id` is filtered out (path configurable via the `keepaliveFile` plugin setting).

## Setup

### 1. niri config

Add a named workspace and a keybinding to `~/.config/niri/config.kdl`:

```kdl
workspace "minimized" {
    // optional: pin it to a secondary monitor
    open-on-output "DP-3"
}

binds {
    Mod+Shift+M hotkey-overlay-title="Minimize Window" { move-window-to-workspace "minimized" focus=false; }
}
```

### 2. Install the plugin

```sh
git clone https://github.com/AlessandroTelesca/dms-niri-minimize ~/dms-niri-minimize
mkdir -p ~/.config/DankMaterialShell/plugins
ln -s ~/dms-niri-minimize ~/.config/DankMaterialShell/plugins/niriMinimize
```

If the `plugins` folder did not exist before, restart DMS so it starts watching it:

```sh
systemctl --user restart dms
```

### 3. Enable it

```sh
dms ipc call plugins enable niriMinimize
```

Then add **Niri Minimize** to the bar in DMS Settings → Dank Bar → widgets.

## Notes

- Named workspaces in niri always exist and sit at the top of their monitor's
  workspace list, so `minimized` is visible in the overview and in DMS's
  workspace indicator.
- The alt-tab restore triggers whenever focus jumps from another workspace onto a
  window on `minimized`, so switching to `minimized` with a workspace keybinding
  also pulls its focused window out. Clicking windows while you are already on
  `minimized` leaves them there.
- Restoring uses niri's IPC with the workspace's unique id, so it works with
  multiple monitors (where workspace indexes repeat per monitor).

Tested with niri 26.04 and DankMaterialShell 1.4.4.

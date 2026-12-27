pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "OsdPlacement.js" as Placement
import "HyprlandBindings.js" as Bindings
import "HyprlandScreenshot.js" as Capture
import "KeybindsKeymap.js" as Keymap

Scope {
    id: root
    property string compositor: "default"
    property bool refreshFullscreen: false
    readonly property bool hyprland: compositor === "hyprland"
    readonly property string focusedOutput: hyprland ? Hyprland.focusedMonitor?.name || "" : ""
    readonly property list<string> bindingsCommand: hyprland ? ["timeout", "--kill-after=1s", "3s", "hyprctl", "-j", "binds"] : []
    readonly property list<string> keymapCommand: hyprland ? ["timeout", "--kill-after=0.5s", "1s", "hyprctl", "--batch", "j/devices;j/getoption input:kb_file"] : []
    readonly property list<string> captureSnapshotCommand: hyprland
        ? ["timeout", "--kill-after=1s", "1s", "hyprctl", "-j", "--batch", "layers;monitors;clients;cursorpos"] : []
    signal customEvent(string message)

    function monitor(output: string): var {
        return hyprland ? Hyprland.monitors.values.find(candidate => candidate.name === output) ?? null : null;
    }

    function activeWorkspace(output: string): var {
        const workspace = monitor(output)?.activeWorkspace;
        return workspace ? {id: workspace.id, fullscreen: workspace.hasFullscreen === true} : null;
    }

    function workspaces(output: string): var {
        const target = monitor(output);
        if (!target)
            return [];
        return Hyprland.workspaces.values.filter(workspace => regularWorkspace(workspace, target))
            .map(workspace => ({
                id: workspace.id, empty: !!workspace.toplevels && workspace.toplevels.values.length === 0,
                urgent: workspace.urgent === true
            })).sort((left, right) => left.id - right.id);
    }

    function regularWorkspace(workspace, target): bool {
        return workspace && workspace.monitor?.id === target.id && workspace.monitor?.name === target.name
            && workspace.name !== "special" && !workspace.name.startsWith("special:");
    }

    function activateWorkspace(output: string, id: int): void {
        const target = monitor(output);
        const workspace = target && Hyprland.workspaces.values.find(value => value.id === id && regularWorkspace(value, target));
        if (!workspace) {
            console.warn("Workspace activation skipped: workspace no longer exists on output", output, id);
            return;
        }
        workspace.activate();
    }

    function edgeOccupied(output: string): bool {
        const target = monitor(output);
        if (!target || !refreshFullscreen)
            return false;
        // Hyprland's workspace flag includes maximized windows. Only internal
        // FSMODE_FULLSCREEN covers Top.
        const special = target.lastIpcObject?.specialWorkspace?.address;
        const workspace = target.activeWorkspace;
        return Hyprland.toplevels.values.some(window => {
            const client = window.lastIpcObject;
            if (client?.fullscreen !== 2 || !client.mapped || client.hidden || client.monitor !== target.id)
                return false;
            return special ? client.workspace?.address === special : !!workspace && window.workspace === workspace;
        });
    }

    function osdFullscreen(output: string): bool {
        return hyprland && Placement.fullscreen(output, Hyprland.monitors.values, Hyprland.toplevels.values, Hyprland.activeToplevel);
    }

    function notificationFullscreen(output: string): var {
        const target = monitor(output);
        const workspace = target?.activeWorkspace;
        if (!workspace || !workspace.lastIpcObject || workspace.lastIpcObject.id !== workspace.id)
            return null;
        const active = Hyprland.activeToplevel;
        if (workspace.hasFullscreen === true || active?.monitor === target && active.wayland?.fullscreen === true)
            return true;
        if (Hyprland.toplevels.values.some(window => window.monitor === target && window.workspace === workspace && window.wayland?.fullscreen === true))
            return true;
        return typeof workspace.hasFullscreen === "boolean" ? false : null;
    }

    function translateBindings(text: string): var {
        if (!hyprland)
            throw new Error("Bindings are unavailable");
        return Bindings.translate(text);
    }

    function translateKeymap(text: string): var {
        if (!hyprland)
            throw new Error("Keymap is unavailable");
        return Keymap.metadata(text);
    }

    function translateCaptureSnapshot(text: string): var {
        if (!hyprland)
            throw new Error("Capture geometry is unavailable");
        return Capture.snapshot(text);
    }

    // Quickshell refreshes workspaces on fullscreen events, but the internal
    // mode lives in j/clients. Coalesce event bursts once for all outputs.
    Timer {
        id: refresh
        running: root.hyprland && root.refreshFullscreen
        interval: 50
        onTriggered: {
            Hyprland.refreshMonitors();
            Hyprland.refreshToplevels();
        }
    }
    Connections {
        target: root.hyprland ? Hyprland : null
        function onRawEvent(event) {
            if (event.name === "custom")
                root.customEvent(String(event.data));
            if (root.refreshFullscreen && ["fullscreen", "openwindow", "workspacev2", "movewindowv2", "moveworkspacev2", "activespecial", "monitoraddedv2", "monitorremoved"].includes(event.name))
                refresh.restart();
        }
    }
}

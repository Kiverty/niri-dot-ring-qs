pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Follows `niri msg --json event-stream` and works out where the focused
// window is, in global logical coordinates (the same space as screen.x/y).
Singleton {
    id: root

    // {id, x, y, width, height, desk} or null. Replaced as a whole on every change.
    property var inFocus: null
    property bool overview: false
    readonly property real corner: 16

    property var windows: ({})
    property var workspaces: ({})
    property var outputs: ({})
    property var focusedId: null

    function recompute() {
        const w = focusedId === null ? undefined : windows[focusedId];
        let next = null;
        if (w && w.layout && w.layout.tile_pos_in_workspace_view) {
            const ws = workspaces[w.workspace_id];
            const out = ws && ws.output ? outputs[ws.output] : undefined;
            if (out) {
                const pos = w.layout.tile_pos_in_workspace_view;
                const size = w.layout.tile_size;
                const r = {
                    id: w.id,
                    x: out.x + pos[0],
                    y: out.y + pos[1],
                    width: size[0],
                    height: size[1],
                    desk: w.workspace_id
                };
                if (visibleShare(r, out) >= 0.3) next = r;
            }
        }
        const p = inFocus;
        if (next === null && p === null) return;
        if (next && p && next.id === p.id && next.desk === p.desk
                && next.x === p.x && next.y === p.y
                && next.width === p.width && next.height === p.height) return;
        inFocus = next;
    }

    // Fraction of rect r that lies on output o.
    function visibleShare(r, o) {
        const w = Math.max(0, Math.min(r.x + r.width, o.x + o.width) - Math.max(r.x, o.x));
        const h = Math.max(0, Math.min(r.y + r.height, o.y + o.height) - Math.max(r.y, o.y));
        const a = r.width * r.height;
        return a > 0 ? (w * h) / a : 0;
    }

    function schedule() { Qt.callLater(root.recompute); }

    function handle(ev) {
        if (ev.WindowsChanged) {
            const m = {};
            focusedId = null;
            for (const w of ev.WindowsChanged.windows) {
                m[w.id] = w;
                if (w.is_focused) focusedId = w.id;
            }
            windows = m;
        } else if (ev.WindowOpenedOrChanged) {
            const w = ev.WindowOpenedOrChanged.window;
            windows[w.id] = w;
            if (w.is_focused) focusedId = w.id;
            else if (focusedId === w.id) focusedId = null;
        } else if (ev.WindowClosed) {
            delete windows[ev.WindowClosed.id];
            if (focusedId === ev.WindowClosed.id) focusedId = null;
        } else if (ev.WindowFocusChanged) {
            const id = ev.WindowFocusChanged.id;
            focusedId = id === undefined ? null : id;
        } else if (ev.WindowLayoutsChanged) {
            for (const [id, layout] of ev.WindowLayoutsChanged.changes) {
                if (windows[id]) windows[id].layout = layout;
            }
        } else if (ev.WorkspacesChanged) {
            const m = {};
            for (const ws of ev.WorkspacesChanged.workspaces) m[ws.id] = ws;
            workspaces = m;
            outputsProc.running = true;
        } else if (ev.OverviewOpenedOrClosed) {
            overview = ev.OverviewOpenedOrClosed.is_open;
            return;
        } else {
            return;
        }
        schedule();
    }

    Process {
        id: stream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (!line) return;
                let ev;
                try { ev = JSON.parse(line); } catch (e) { return; }
                root.handle(ev);
            }
        }
        onExited: reconnect.start()
    }

    Timer {
        id: reconnect
        interval: 1000
        onTriggered: stream.running = true
    }

    Process {
        id: outputsProc
        command: ["niri", "msg", "--json", "outputs"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                const m = {};
                for (const name in d) {
                    const l = d[name].logical;
                    if (l) m[name] = { x: l.x, y: l.y, width: l.width, height: l.height };
                }
                root.outputs = m;
                root.schedule();
            }
        }
    }
}

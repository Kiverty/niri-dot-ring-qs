import Quickshell
import Quickshell.Wayland
import QtQuick

// One per screen: the halo (below windows) and the flying dots (above them).
// Two renderers, picked by Profile.lean:
//  - classic: one shader over the window's whole box, full-screen canvas for the dots;
//  - lean:    the halo as thin bands round each rect, dots on a one-texel-per-cell canvas.
Scope {
    id: ring

    property ShellScreen screen
    readonly property real sx: screen ? screen.x : 0
    readonly property real sy: screen ? screen.y : 0
    readonly property real sw: screen ? screen.width : 0
    readonly property real sh: screen ? screen.height : 0
    readonly property real dpr: base.devicePixelRatio > 0 ? base.devicePixelRatio : 1
    // Dot pitch and size in whole physical pixels, so dots stay crisp at fractional scales.
    readonly property int pitchPx: 6
    readonly property int dotPx: 5
    readonly property real cell: pitchPx / dpr
    readonly property real fill: dotPx / pitchPx
    // How far past the window edge the halo can reach (bloom included).
    readonly property real reach: 28
    // Dot grid size, for the lean renderer.
    readonly property int cols: Math.ceil(sw / cell)
    readonly property int rows: Math.ceil(sh / cell)

    function local(r) {
        return r ? Qt.vector4d(r.x - sx, r.y - sy, r.width, r.height) : Qt.vector4d(0, 0, 0, 0);
    }

    // Screen-local rect snapped outwards to the dot grid and clipped to the screen.
    function snap(x0, y0, x1, y1) {
        x0 = Math.max(0, Math.floor(x0 / cell) * cell);
        y0 = Math.max(0, Math.floor(y0 / cell) * cell);
        x1 = Math.min(sw, Math.ceil(x1 / cell) * cell);
        y1 = Math.min(sh, Math.ceil(y1 / cell) * cell);
        if (!(x1 > x0 && y1 > y0)) return Qt.rect(0, 0, 0, 0);
        return Qt.rect(x0, y0, x1 - x0, y1 - y0);
    }

    // Screen-local box covering the visible rects plus the halo, snapped to the dot grid.
    function box(a, b) {
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const r of [a, b]) {
            if (!r) continue;
            x0 = Math.min(x0, r.x - sx - reach);
            y0 = Math.min(y0, r.y - sy - reach);
            x1 = Math.max(x1, r.x - sx + r.width + reach);
            y1 = Math.max(y1, r.y - sy + r.height + reach);
        }
        return snap(x0, y0, x1, y1);
    }

    // One side of the halo round rect r: 0 top, 1 right, 2 bottom, 3 left.
    // Each strip reaches `corner` px into the window so rounded corners are covered.
    function band(r, side, gain) {
        if (!r || !(gain > 0)) return Qt.rect(0, 0, 0, 0);
        const k = Niri.corner;
        const x = r.x - sx, y = r.y - sy, x1 = x + r.width, y1 = y + r.height;
        switch (side) {
        case 0: return snap(x - reach, y - reach, x1 + reach, y + k);
        case 1: return snap(x1 - k, y + k, x1 + reach, y1 - k);
        case 2: return snap(x - reach, y1 - k, x1 + reach, y1 + reach);
        default: return snap(x - reach, y + k, x + k, y1 - k);
        }
    }

    PanelWindow {
        id: base
        screen: ring.screen
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "dotring"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        mask: Region {}

        Loader {
            anchors.fill: parent
            sourceComponent: Profile.lean ? leanHalo : classicHalo
        }

        Component {
            id: classicHalo
            Item {
                ShaderEffect {
                    id: fx
                    readonly property rect area: ring.box(
                        RingState.nowGain > 0 ? RingState.now : null,
                        RingState.wasGain > 0 ? RingState.was : null)

                    x: area.x
                    y: area.y
                    width: area.width
                    height: area.height
                    visible: !RingState.hidden && width > 0 && height > 0

                    property real time: RingState.time
                    property real cell: ring.cell
                    property real fill: ring.fill
                    property real nowGain: RingState.nowGain * RingState.bloom
                    property real wasGain: RingState.wasGain
                    property real corner: Niri.corner
                    property vector2d origin: Qt.vector2d(x, y)
                    property vector2d size: Qt.vector2d(width, height)
                    property vector4d now: ring.local(RingState.now)
                    property vector4d was: ring.local(RingState.was)
                    property color ink: Tint.dot

                    fragmentShader: Qt.resolvedUrl("Ring.frag.qsb")
                }
            }
        }

        Component {
            id: leanHalo
            Item {
                // index >> 2: 0 = now, 1 = was; index & 3: top, right, bottom, left.
                Repeater {
                    model: 8
                    ShaderEffect {
                        required property int index
                        readonly property bool isWas: index >= 4
                        readonly property rect area: ring.band(
                            isWas ? RingState.was : RingState.now, index & 3,
                            isWas ? RingState.wasGain : RingState.nowGain)

                        x: area.x
                        y: area.y
                        width: area.width
                        height: area.height
                        visible: !RingState.hidden && width > 0 && height > 0

                        property real time: RingState.time
                        property real cell: ring.cell
                        property real fill: ring.fill
                        property real nowGain: RingState.nowGain * RingState.bloom
                        property real wasGain: RingState.wasGain
                        property real corner: Niri.corner
                        property vector2d origin: Qt.vector2d(x, y)
                        property vector2d size: Qt.vector2d(width, height)
                        property vector4d now: ring.local(RingState.now)
                        property vector4d was: ring.local(RingState.was)
                        property color ink: Tint.dot

                        fragmentShader: Qt.resolvedUrl("Ring.frag.qsb")
                    }
                }
            }
        }
    }

    PanelWindow {
        id: sky
        screen: ring.screen
        // Classic: only mapped while dots are in flight. Lean: always mapped (an idle,
        // empty surface costs nothing), since mapping it at the start of every flight
        // stalls the first ~60 ms of the animation.
        visible: Profile.lean || (RingState.flying && !RingState.hidden)
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "dotring"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        mask: Region {}

        Loader {
            anchors.fill: parent
            sourceComponent: Profile.lean ? leanSky : classicSky
        }

        Component {
            id: classicSky
            Canvas {
                id: canvas

                onPaint: {
                    const t0 = Date.now();
                    const ctx = getContext("2d");
                    ctx.reset();
                    const f = RingState.flock;
                    if (!f.length) return;
                    const c = ring.cell, s = c * ring.fill;
                    ctx.fillStyle = Tint.dot;
                    let alpha = -1;
                    for (let i = 0; i < f.length; i += 3) {
                        const x = f[i] - ring.sx, y = f[i + 1] - ring.sy;
                        if (x < -c || y < -c || x > width || y > height) continue;
                        // Quantise alpha so we don't change state for every dot.
                        const a = Math.round(f[i + 2] * 16) / 16;
                        if (a <= 0) continue;
                        if (a !== alpha) { ctx.globalAlpha = a; alpha = a; }
                        ctx.fillRect(Math.floor(x / c) * c, Math.floor(y / c) * c, s, s);
                    }
                    if (RingState.stats) RingState.stats.paint = Math.max(RingState.stats.paint, Date.now() - t0);
                }

                Connections {
                    target: RingState
                    function onFrame() { canvas.requestPaint(); }
                }
            }
        }

        Component {
            id: leanSky
            Item {
                // One backing pixel per dot cell; Birds.frag draws the dots from it.
                Canvas {
                    id: grid
                    width: ring.cols / ring.dpr
                    height: ring.rows / ring.dpr

                    onPaint: {
                        const t0 = Date.now();
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        const f = RingState.flock;
                        if (!f.length) return;
                        const c = ring.cell, p = 1 / ring.dpr;
                        ctx.fillStyle = "white";
                        let alpha = -1;
                        for (let i = 0; i < f.length; i += 3) {
                            const cx = Math.floor((f[i] - ring.sx) / c), cy = Math.floor((f[i + 1] - ring.sy) / c);
                            if (cx < 0 || cy < 0 || cx >= ring.cols || cy >= ring.rows) continue;
                            const a = Math.round(f[i + 2] * 16) / 16;
                            if (a <= 0) continue;
                            if (a !== alpha) { ctx.globalAlpha = a; alpha = a; }
                            ctx.fillRect(cx * p, cy * p, p, p);
                        }
                        if (RingState.stats) RingState.stats.paint = Math.max(RingState.stats.paint, Date.now() - t0);
                    }

                    Connections {
                        target: RingState
                        function onFrame() { grid.requestPaint(); }
                    }
                }

                ShaderEffectSource {
                    id: tex
                    sourceItem: grid
                    hideSource: true
                    smooth: false
                    live: true
                }

                ShaderEffect {
                    anchors.fill: parent
                    visible: RingState.flying && !RingState.hidden
                    property var src: tex
                    property real cell: ring.cell
                    property real fill: ring.fill
                    property vector2d size: Qt.vector2d(width, height)
                    property vector2d grid: Qt.vector2d(ring.cols, ring.rows)
                    property color ink: Tint.dot

                    fragmentShader: Qt.resolvedUrl("Birds.frag.qsb")
                }
            }
        }
    }
}

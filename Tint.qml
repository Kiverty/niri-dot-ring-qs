pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Colour + options, written by Noctalia from
// ~/.config/noctalia/templates/dotring-colors.json (ANSI color2).
Singleton {
    id: root

    property color ink: "#e4b867"
    property bool shimmer: true
    // Power tier: "auto" follows power-profiles-daemon, or force
    // "performance" | "balanced" | "power-saver". See Profile.qml.
    property string profile: "auto"
    // Renderer on the performance tier: "classic" (original) or "lean".
    property string performanceRing: "classic"
    // Log frame pacing per transition.
    property bool debug: false
    // Colour boost; 1.0 = the exact template colour.
    property real vivid: 1.4
    readonly property color dot: boost(ink, vivid)

    // Raise chroma in OKLCH (and pull very light colours down a little),
    // then reduce chroma until the result fits in sRGB. Hue is kept.
    function boost(c, v) {
        if (v === 1) return c;
        const lin = x => x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4);
        const gam = x => x <= 0.0031308 ? 12.92 * x : 1.055 * Math.pow(x, 1 / 2.4) - 0.055;
        const r = lin(c.r), g = lin(c.g), b = lin(c.b);
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
        const L = 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s;
        const A = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
        const B = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
        const C = Math.hypot(A, B), h = Math.atan2(B, A);
        const L2 = L - (v - 1) * 0.5 * Math.max(0, L - 0.62);
        let C2 = C * v + (v - 1) * 0.06 * Math.min(1, C / 0.03);
        let out = [c.r, c.g, c.b];
        for (let i = 0; i < 60; i++) {
            const a2 = C2 * Math.cos(h), b2 = C2 * Math.sin(h);
            const l3 = Math.pow(L2 + 0.3963377774 * a2 + 0.2158037573 * b2, 3);
            const m3 = Math.pow(L2 - 0.1055613458 * a2 - 0.0638541728 * b2, 3);
            const s3 = Math.pow(L2 - 0.0894841775 * a2 - 1.2914855480 * b2, 3);
            out = [4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3,
                   -1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3,
                   -0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3];
            if (out.every(x => x >= -1e-4 && x <= 1 + 1e-4)) break;
            C2 *= 0.95;
        }
        const k = x => gam(Math.min(1, Math.max(0, x)));
        return Qt.rgba(k(out[0]), k(out[1]), k(out[2]), 1);
    }

    function apply(text) {
        try {
            const o = JSON.parse(text);
            if (typeof o.ink === "string" && o.ink.length > 0) root.ink = o.ink;
            if (typeof o.shimmer === "boolean") root.shimmer = o.shimmer;
            if (typeof o.vivid === "number" && o.vivid >= 0) root.vivid = o.vivid;
            root.profile = typeof o.profile === "string" ? o.profile : "auto";
            root.performanceRing = o.performance_ring === "lean" ? "lean" : "classic";
            root.debug = o.debug === true;
        } catch (e) {
            console.warn("dotring: bad colors.json:", e);
        }
    }

    FileView {
        id: file
        path: Quickshell.shellPath("colors.json")
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.apply(text())
    }
}

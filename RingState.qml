pragma Singleton
import Quickshell
import QtQuick

// Where the ring is and how it moves between windows. Global logical coordinates.
Singleton {
    id: root

    // Rects are {x, y, width, height} or null.
    property var now: null
    property var was: null
    property real nowGain: 0
    property real wasGain: 0
    property real bloom: 1
    property real time: 0

    // Flying dots: flat [x, y, alpha, x, y, alpha, ...], global coords.
    property var flock: []
    readonly property bool flying: flock.length > 0

    readonly property bool hidden: Niri.overview
    readonly property bool lit: now !== null && nowGain > 0 && !hidden

    signal frame()

    property var nowId: null
    property var nowDesk: null

    // Current transition.
    property string kind: ""      // "", "flock", "gather", "out"
    property real t0: 0
    property real dur: 0
    property real wasFrom: 1
    property var birds: []

    readonly property real bloomMs: 520
    readonly property real outMs: 300

    // ---- helpers -------------------------------------------------------

    function ramp(x, a, b) { return b <= a ? (x >= b ? 1 : 0) : Math.max(0, Math.min(1, (x - a) / (b - a))); }
    function ease(x) { return x * x * (3 - 2 * x); }
    function easeOut(x) { const y = 1 - x; return 1 - y * y * y; }

    function rectOf(f) { return { x: f.x, y: f.y, width: f.width, height: f.height }; }

    function radiusOf(r) { return Math.max(0, Math.min(Niri.corner, r.width / 2, r.height / 2)); }

    function perimeter(r) {
        const k = radiusOf(r);
        return 2 * (r.width - 2 * k) + 2 * (r.height - 2 * k) + 2 * Math.PI * k;
    }

    // Point at distance s clockwise round the rounded edge of r from its
    // top-left, pushed `off` px outwards.
    function edge(s, r, off) {
        const k = radiusOf(r);
        const w = r.width - 2 * k, h = r.height - 2 * k, a = Math.PI * k / 2;
        const P = 2 * (w + h) + 4 * a;
        s = ((s % P) + P) % P;
        const arc = (cx, cy, from, t) => {
            const th = from + (a > 0 ? t / a : 0) * Math.PI / 2;
            return [cx + (k + off) * Math.cos(th), cy + (k + off) * Math.sin(th)];
        };
        if (s < w) return [r.x + k + s, r.y - off];
        s -= w;
        if (s < a) return arc(r.x + r.width - k, r.y + k, -Math.PI / 2, s);
        s -= a;
        if (s < h) return [r.x + r.width + off, r.y + k + s];
        s -= h;
        if (s < a) return arc(r.x + r.width - k, r.y + r.height - k, 0, s);
        s -= a;
        if (s < w) return [r.x + r.width - k - s, r.y + r.height + off];
        s -= w;
        if (s < a) return arc(r.x + k, r.y + r.height - k, Math.PI / 2, s);
        s -= a;
        if (s < h) return [r.x - off, r.y + r.height - k - s];
        s -= h;
        return arc(r.x + k, r.y + k, Math.PI, s);
    }

    // Most dots sit close to the edge, a few further out, like the halo.
    function haloOff() { const u = Math.random(); return 1 + 10 * u * u; }

    // ---- transitions ---------------------------------------------------

    function begin(k, d) {
        report();
        kind = k;
        dur = d;
        t0 = Date.now();
        acc = 0;
        stats = Tint.debug ? { kind: k, tier: Profile.tier, lean: Profile.lean, birds: birds.length,
                               frames: 0, gap: 0, gapAt: 0, slow: [], last: 0, paint: 0 } : null;
        ticking = true;
    }

    function shuffle(list) {
        for (let i = list.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            const t = list[i]; list[i] = list[j]; list[j] = t;
        }
        return list;
    }

    // Point on the edge of r plus its outward normal: [x, y, nx, ny].
    function edgeN(s, r, off) {
        const p = edge(s, r, off), q = edge(s, r, off + 1);
        const nx = q[0] - p[0], ny = q[1] - p[1];
        const l = Math.hypot(nx, ny) || 1;
        return [p[0], p[1], nx / l, ny / l];
    }

    // Push a point out along its normal plus a random direction, by lo..hi px.
    function burst(e, lo, hi) {
        const d = lo + (hi - lo) * Math.random();
        const a = Math.random() * 2 * Math.PI;
        const nx = e[2] * 0.7 + Math.cos(a) * 0.6, ny = e[3] * 0.7 + Math.sin(a) * 0.6;
        const l = Math.hypot(nx, ny) || 1;
        return [e[0] + nx / l * d, e[1] + ny / l * d];
    }

    // n points spread round the edge of r, in random order.
    function targets(r, n) {
        const P = perimeter(r), list = [];
        for (let i = 0; i < n; i++) list.push(edgeN((i + Math.random()) / n * P, r, haloOff()));
        return shuffle(list);
    }

    // Birds fly a cubic Bézier p0 -> p1 -> p2 -> p3 with a per-bird delay and length.
    function bird(p0, p1, p2, p3, d) {
        const delay = 0.2 * d * Math.random();
        const len = (d - delay) * (0.75 + 0.2 * Math.random());
        return { p0x: p0[0], p0y: p0[1], p1x: p1[0], p1y: p1[1],
                 p2x: p2[0], p2y: p2[1], p3x: p3[0], p3y: p3[1],
                 delay: delay, len: len };
    }

    // Scatter off the old ring, regroup as a cloud round the new one, settle in.
    // `lo`/`hi` scale how far the dots scatter.
    function startFlock(from, to, d, n, lo, hi) {
        const fromGain = nowGain * Math.max(1, bloom);
        was = from;
        wasFrom = Math.min(1, fromGain);
        wasGain = wasFrom;
        now = to;
        nowGain = 0;
        bloom = 1;

        const Pa = perimeter(from);
        const ends = targets(to, n);
        const list = [];
        for (let i = 0; i < n; i++) {
            const src = edgeN((i + Math.random()) / n * Pa, from, haloOff());
            const dst = ends[i];
            list.push(bird(src, burst(src, lo, hi), burst(dst, lo * 0.75, hi * 0.85), dst, d));
        }
        birds = list;
        begin("flock", d);
    }

    // Dots drift in from a loose cloud round the window and settle in random order.
    function startGather(to, d, n) {
        was = null;
        wasGain = 0;
        now = to;
        nowGain = 0;
        bloom = 1;
        const P = perimeter(to);
        const ends = targets(to, n);
        const list = [];
        for (let i = 0; i < n; i++) {
            const src = edgeN(Math.random() * P, to, 30 + 150 * Math.random());
            const dst = ends[i];
            list.push(bird(src, src, burst(dst, 10, 60), dst, d));
        }
        birds = list;
        begin("gather", d);
    }

    function startOut() {
        was = null;
        wasGain = 0;
        wasFrom = nowGain * bloom;
        bloom = 1;
        birds = [];
        flock = [];
        begin("out", outMs);
    }

    function report() {
        if (!stats) return;
        const ms = Date.now() - t0;
        console.info(`dotring ${stats.kind} [${stats.tier}${stats.lean ? ", lean" : ", classic"}] `
                    + `${stats.birds} birds: ${stats.frames} frames in ${ms} ms `
                    + `(${(stats.frames * 1000 / Math.max(1, ms)).toFixed(0)} fps), `
                    + `${stats.ticks || 0} ticks, max gap ${stats.gap} ms, max paint ${stats.paint} ms; gaps>25ms (ms@t): ${stats.slow.join(" ")}`);
        stats = null;
    }

    function settle() {
        report();
        kind = "";
        birds = [];
        if (flock.length) { flock = []; frame(); }
        was = null;
        wasGain = 0;
        bloom = 1;
        ticking = false;
    }

    // Frame-cap accumulator and debug pacing stats.
    property real acc: 0
    property var stats: null

    function step(dt) {
        if (stats) stats.ticks = (stats.ticks || 0) + 1;
        acc += dt;
        // Ticks arrive at the panel rate (~8.3 ms at 120 Hz); allow a quarter frame of slack
        // so a 16.7 ms budget means exactly every other tick, not a 2/3 tick mix.
        if (Profile.t.frameMs > 0 && acc * 1000 < Profile.t.frameMs * 0.75) return;
        if (Tint.shimmer) time += acc;
        acc = 0;
        const e = Date.now() - t0;
        if (stats) {
            const now_ = Date.now();
            if (stats.last) {
                const g = now_ - stats.last;
                if (g > stats.gap) { stats.gap = g; stats.gapAt = e; }
                if (g > 25) stats.slow.push(`${g}@${e}`);
            }
            stats.last = now_;
            stats.frames++;
        }
        const d = dur;

        if (kind === "out") {
            nowGain = wasFrom * (1 - ease(ramp(e, 0, d)));
            if (e >= d) { now = null; nowId = null; nowGain = 0; settle(); }
            return;
        }

        const arrive = kind === "flock" ? 0.75 * d : 0.6 * d;
        wasGain = wasFrom * (1 - ease(ramp(e, 0, 0.3 * d)));
        nowGain = ease(ramp(e, arrive, d));
        bloom = e < d ? 1.8 : 1.8 - 0.8 * ease(ramp(e, d, d + bloomMs));

        if (birds.length && e < d + 140) {
            const fade = 1 - ramp(e, 0.85 * d, d + 140);
            const out = new Array(birds.length * 3);
            let j = 0;
            for (const b of birds) {
                const raw = ramp(e - b.delay, 0, b.len);
                const u = kind === "flock" ? ease(raw) : easeOut(raw);
                const v = 1 - u;
                const w0 = v * v * v, w1 = 3 * v * v * u, w2 = 3 * v * u * u, w3 = u * u * u;
                out[j++] = w0 * b.p0x + w1 * b.p1x + w2 * b.p2x + w3 * b.p3x;
                out[j++] = w0 * b.p0y + w1 * b.p1y + w2 * b.p2y + w3 * b.p3y;
                out[j++] = kind === "gather" ? fade * ramp(e - b.delay, 0, 120) : fade;
            }
            flock = out;
            frame();
        } else if (birds.length) {
            birds = [];
            flock = [];
            frame();
        }

        if (e >= d + bloomMs) settle();
    }

    // ---- focus tracking ------------------------------------------------

    function follow(f) {
        if (hidden) {
            // Positions don't match the zoomed overview; just remember the target.
            if (kind) settle();
            now = f ? rectOf(f) : null;
            nowId = f ? f.id : null;
            nowDesk = f ? f.desk : null;
            nowGain = f ? 1 : 0;
            return;
        }
        if (!f) {
            if (now !== null && kind !== "out") startOut();
            return;
        }
        const r = rectOf(f);
        const live = now !== null && (kind !== "out" || nowGain > 0.05);
        const sameDesk = live && nowDesk === f.desk;

        if (live && nowId === f.id && sameDesk && kind !== "out") {
            const jump = Math.max(Math.abs(r.x - now.x), Math.abs(r.y - now.y),
                                  Math.abs(r.width - now.width), Math.abs(r.height - now.height));
            if (jump > 40) startFlock(now, r, Profile.t.move[0], Profile.t.move[1], 15, 50);
            else now = r;
        } else if (sameDesk) {
            startFlock(now, r, Profile.t.flock[0], Profile.t.flock[1], 40, 160);
        } else {
            startGather(r, Profile.t.gather[0], Profile.t.gather[1]);
        }
        nowId = f.id;
        nowDesk = f.desk;
    }

    Connections {
        target: Niri
        function onInFocusChanged() { root.follow(Niri.inFocus); }
        function onOverviewChanged() {
            if (Niri.overview) {
                if (root.kind) root.settle();
                return;
            }
            // Back from the overview: gather on whatever is focused now.
            const f = Niri.inFocus;
            root.now = null;
            root.nowGain = 0;
            if (f) {
                root.startGather(root.rectOf(f), Profile.t.gather[0], Profile.t.gather[1]);
                root.nowId = f.id;
                root.nowDesk = f.desk;
            }
        }
    }

    // True while a transition runs.
    property bool ticking: false

    // Uncapped tiers: step on every frame. A running FrameAnimation makes Qt render
    // every vsync (120 Hz), which is what performance wants.
    FrameAnimation {
        id: clock
        running: root.ticking && !(Profile.t.frameMs > 0)
        onTriggered: root.step(Math.min(frameTime, 0.1))
    }

    // Capped tiers: a plain timer, so Qt only renders the frames where something moved.
    // (A capped FrameAnimation still renders and commits every vsync.)
    Timer {
        id: capped
        property real last: 0
        interval: Math.max(1, Math.round(Profile.t.frameMs))
        repeat: true
        running: root.ticking && Profile.t.frameMs > 0
        onRunningChanged: last = Date.now()
        onTriggered: {
            const now_ = Date.now();
            root.step(Math.min((now_ - last) / 1000, 0.1));
            last = now_;
        }
    }

    // Slow shimmer while lit and idle.
    Timer {
        interval: Math.max(1, Profile.t.shimmerMs)
        repeat: true
        running: Tint.shimmer && Profile.t.shimmerMs > 0 && root.lit && !root.ticking
        onTriggered: root.time += interval / 1000
    }

    Component.onCompleted: follow(Niri.inFocus)
}

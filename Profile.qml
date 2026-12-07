pragma Singleton
import Quickshell
import Quickshell.Services.UPower
import QtQuick

// Ring settings per power-profiles-daemon profile.
// colors.json: "profile" forces a tier ("auto" follows the daemon);
// "performance_ring": "classic" | "lean" picks the renderer on performance.
Singleton {
    id: root

    readonly property string tier: Tint.profile !== "auto" ? Tint.profile
        : PowerProfiles.profile === PowerProfile.Performance ? "performance"
        : PowerProfiles.profile === PowerProfile.PowerSaver ? "power-saver" : "balanced"

    // flock / move / gather: [duration ms, bird count]. frameMs 0 = update every frame (120 fps);
    // 16.7 = 60 fps, 25 = 40 fps.
    // shimmerMs 0 = no shimmer (static halo between transitions).
    readonly property var tiers: ({
        "performance": { flock: [1200, 900], move: [500, 500], gather: [650, 700], frameMs: 0,  shimmerMs: 80 },
        "balanced":    { flock: [1100, 600], move: [450, 350], gather: [600, 450], frameMs: 16.7, shimmerMs: 120 },
        "power-saver": { flock: [850, 320],  move: [350, 200], gather: [500, 240], frameMs: 25,   shimmerMs: 0 }
    })
    readonly property var t: tiers[tier] ?? tiers["balanced"]

    // Classic renderer (full-screen canvas, full-box shader) only on performance,
    // and only while performance_ring is "classic".
    readonly property bool lean: tier !== "performance" || Tint.performanceRing === "lean"
}

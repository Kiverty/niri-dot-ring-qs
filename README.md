# Niri dot ring
# This file was written by Claude (i'm too lazy)

A dotted focus ring for niri, drawn by Quickshell: a shimmering dotted halo around
the focused window. When focus changes, the dots scatter and regather around the
new window. The colour comes from Noctalia, and the rendering adapts to the active
power-profiles-daemon profile.

## Files

### In this folder (`~/.config/quickshell/dotring/`)

| File | What it does |
|---|---|
| `shell.qml` | Entry point; puts one ring on each monitor |
| `Ring.qml` | The ring on one monitor: the halo around the window and the flying dots |
| `RingState.qml` | Moves the ring between windows: dot flights, animation timing, shimmer timer |
| `Niri.qml` | Listens to niri for the focused window's position and size |
| `Tint.qml` | Reads `colors.json` and boosts the colour |
| `Profile.qml` | Settings for each power profile (frame rate, shimmer, dot counts) |
| `Ring.frag` + `Ring.frag.qsb` | Halo shader, source and compiled |
| `Birds.frag` + `Birds.frag.qsb` | Flying-dot shader, source and compiled |
| `colors.json` | Colour and options. Noctalia rewrites it, so don't edit it by hand when you use Noctalia |

### Outside this folder

- `~/.config/noctalia/templates/dotring-colors.json`: the template Noctalia fills in to produce `colors.json`.
- `~/.config/noctalia/config.toml`: the `[theme.templates.user.dotring]` section.
- `~/.config/niri/config.kdl`: the autostart line, focus-ring `off`, shadow `off`, and `geometry-corner-radius`.

## Installing

1. **Dependencies**
   - niri, build more recent than the latest release (beta versions). The ring relies on `tile_pos_in_workspace_view` in niri's event stream.
   - Quickshell 0.3 or newer:
     - Arch: `pacman -S quickshell`
     - Fedora: the `errornointernet/quickshell` COPR
   - power-profiles-daemon, optional. Without it the ring always uses the balanced settings.
   - `qt6-shadertools`, only if you change a `.frag` file.

2. **Copy the folder.** It must be `~/.config/quickshell/dotring/`, because
   `qs -c dotring` looks for that folder name.
   ```sh
   git clone <this-repo> ~/.config/quickshell/dotring
   ```

3. **Test it**
   ```sh
   qs -c dotring          # Ctrl+C to stop
   qs log -c dotring      # check for errors
   ```

4. **niri** (`~/.config/niri/config.kdl`)
   ```kdl
   spawn-at-startup "qs" "-c" "dotring"
   ```
   In the existing `layout { }` block, turn off niri's own ring and the shadows.
   niri refuses a second top-level `layout` block in the same file, so edit the
   one you have:
   ```kdl
   layout {
       focus-ring { off; }
       shadow { off; }
   }
   ```
   Keep the window corner radius equal to `corner` in `Niri.qml` (16 by default):
   ```kdl
   window-rule {
       geometry-corner-radius 16
   }
   ```

5. **Colour**, either way:
   - **With Noctalia:** create `~/.config/noctalia/templates/dotring-colors.json`:
     ```json
     {"ink": "{{colors.terminal_bright_red.default.hex}}", "shimmer": true, "vivid": 1.4, "profile": "auto", "performance_ring": "lean"}
     ```
     and add this to `~/.config/noctalia/config.toml`, with your own home path:
     ```toml
     [theme.templates.user.dotring]
     input_path = "/home/USER/.config/noctalia/templates/dotring-colors.json"
     output_path = "/home/USER/.config/quickshell/dotring/colors.json"
     ```
     Any Noctalia colour key works for `ink`, for example `terminal_normal_green` or `terminal_bright_blue`.
   - **Without Noctalia:** edit `colors.json` directly:
     ```json
     {"ink": "#f38ba8", "shimmer": true, "vivid": 1.4, "profile": "auto", "performance_ring": "lean"}
     ```

6. **Shaders.** You don't need to rebuild the `.qsb` files. Only after editing a `.frag`:
   ```sh
   qsb --qt6 -o Ring.frag.qsb Ring.frag      # on Fedora: /usr/lib64/qt6/bin/qsb
   qsb --qt6 -o Birds.frag.qsb Birds.frag
   ```

## Options (`colors.json` / the Noctalia template)

Changes apply live; no restart is needed.

| Key | Values | Effect |
|---|---|---|
| `ink` | hex colour | Ring colour |
| `vivid` | number, default `1.4` | Colour boost; `1` = colour as given |
| `shimmer` | `true` / `false` | Turns the halo shimmer on or off on every profile |
| `profile` | `"auto"`, `"performance"`, `"balanced"`, `"power-saver"` | `auto` follows power-profiles-daemon; the others force those settings |
| `performance_ring` | `"lean"` / `"classic"` | Renderer on performance. `classic` = the original full-screen renderer (heavier) |
| `debug` | `true` / `false` | Logs the frame rate and longest stall for each focus switch to `qs log -c dotring` |

## Power profiles (`Profile.qml`)

| | Performance | Balanced | Power-saver |
|---|---|---|---|
| Frame rate in flight | 120 fps | 60 fps | 40 fps |
| Shimmer | every 80 ms | every 120 ms | off |
| Dots on a focus switch / window move / gather | 900 / 500 / 700 | 600 / 350 / 450 | 320 / 200 / 240 |

In `tiers`, `frameMs` is the minimum time between frames: `0` means every frame,
`16.7` = 60 fps, `25` = 40 fps. `shimmerMs: 0` turns shimmer off for that profile.

## Screen-dependent settings

- `pitchPx` / `dotPx` in `Ring.qml` are the dot spacing and dot size in physical
  pixels. The defaults (6 / 5) suit a 2880×1800 screen at scale 1.5; for a
  1× screen try about 4 / 3.
- `reach` in `Ring.qml` is how far past the window edge the halo can extend.

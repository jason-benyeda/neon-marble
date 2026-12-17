# Neon Marble

A 3D marble maze for iPhone and WebGL browsers. Roll through a neon arena, synchronize all three uplinks, avoid hazards, and reach the exit before the timer expires.

## Run on a device

1. Open `NeonMarble.xcodeproj` in Xcode 16 or later.
2. Select your iPhone as the run destination and choose the `NeonMarble` scheme.
3. In **Signing & Capabilities**, select your development team.
4. Build and run. Motion controls require a physical device.

The app launches in landscape mode. Hold the phone level, tap **Jack In**, then tilt it to steer and tap to jump. Use **CAL** whenever the neutral angle needs to be recentered.

## Controls

- **iPhone** — Tilt to roll and tap to jump.
- **Browser** — Steer with WASD, arrow keys, a drag, or the gyroscope. Press **Space** or tap to jump.
- **iOS Simulator** — Drag to steer and click to jump.
- **Goal** — Touch down on A, B and C, then roll into the unlocked exit.
- **Hazards** — A hit costs one life and three seconds. You respawn at the last checkpoint.

Build up speed before jumping. The marble keeps its momentum in the air and can clear pink vortexes, land on raised rails and roll off their edges. You get one jump per landing. The outer rim keeps you on the board. When steering by touch, tap with a second finger to jump while dragging.

The iPhone app uses SwiftUI and SceneKit. The browser renders the board with Three.js. The title art and backdrop live in [simulator/](./simulator) as `neon-marble.png` and `horizon.jpg`. Xcode bundles those same files for offline play.

## Layouts and seeds

The title screen previews the actual maze. Tap **Shuffle** to try another layout or **Jack In** to play the one shown. To play a favorite again, tap **Enter Seed** on the start or results screen and type its seed. Any word of up to eight letters and numbers works too. After a run, **Replay This One** repeats the same layout.

Tap the star next to a seed to save it. **Favorites** shows every saved layout as a small map. Tap one to play it. Favorites are stored on the device.

Layouts are generated in `NeonMarble/Level.swift` and checked so that every uplink and the exit can be reached. Changing the generator changes what existing seeds look like.

## Browser simulator

The [browser build](./simulator) bundles Three.js 0.160.1 with its [MIT license](./simulator/vendor/three-LICENSE.txt). It requires WebGL and runs without a package install.

Start a local server on macOS or Linux.

```sh
cd neon-marble
python3 -m http.server 8080 --directory simulator
```

Open <http://localhost:8080>. Use drag controls, WASD/arrow keys, or tap **GYRO** on a supported mobile browser. The simulator has the same layout generator and jump physics as the iOS app, so a seed from one works in the other. Favorites are stored in the browser.

`simulator/level.js` is a port of `NeonMarble/Level.swift`. Change both together, or the same seed will give different layouts.

The `pages` GitHub Actions workflow publishes the contents of `simulator/` through GitHub Pages after each push to `main`.

## Vortex pull and debug controls

Pink vortexes pull the marble toward their centers within 105 arena points. The pull grows quadratically as you approach the damage radius, up to 6% of the original full steering acceleration. Walls block it. Overlapping vortexes share the same cap, and respawns get one second without pull.

- **Browser** — Open <http://localhost:8080/?debug=1> with the server above. Adjust sliders beside the game on wide screens. On smaller screens, **Tune** pauses the run until you close the panel. **Replay seed** starts the same layout from the beginning. **Show pull radius** draws distance guides, including areas shielded by walls.
- **iPhone** — Run the Debug configuration in Xcode. Tap **Tune** on the title or pause screen, adjust the sliders, then tap **Done**. Resume the run or use **Reboot** to compare settings on the same layout.

The **Jump strength** slider adjusts launch speed from 50% to 150%. At 100%, a jump on a level board lasts about 0.46 seconds and clears a 32-point rail. Debug settings save locally. **Reset defaults** restores the original slider values. The normal browser URL and iPhone Release build always use the defaults.

| Setting | Default | Effect |
| --- | ---: | --- |
| Acceleration | 100% | Changes steering force for every control method. |
| Sensitivity | 100% | Scales tilt and drag input outside the dead zone. |
| Dead zone | 0% | Ignores a fraction of analog travel around neutral. Keys are unaffected. |
| Rolling resistance | 100% | Changes how quickly the marble coasts to a stop. |
| Wall bounce | 15% | Controls rebound on impact. |
| Jump strength | 100% | Sets the upward speed at takeoff. |
| Vortex pull | 6% | Sets maximum inward acceleration. Set to zero to disable it. |
| Pull radius | 105 pt | Sets the distance from each vortex center where the pull starts. |

Run the browser physics tests with `node --test tests/*.js`.

On macOS, check the iPhone jump and rail physics across 150 seeds from the repository root.

```sh
swiftc NeonMarble/Level.swift NeonMarble/Physics.swift tests/ios/main.swift -o /tmp/neon-marble-check
/tmp/neon-marble-check
```

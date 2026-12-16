# Neon Marble

A cyberpunk, gyroscope-controlled marble maze for iPhone. Roll through a neon arena, synchronize all three uplinks, avoid hazards, and reach the exit before the timer expires.

## Run on a device

1. Open `NeonMarble.xcodeproj` in Xcode 16 or later.
2. Select your iPhone as the run destination and choose the `NeonMarble` scheme.
3. In **Signing & Capabilities**, select your development team.
4. Build and run. Motion controls require a physical device.

The app launches in landscape mode. Hold the phone level, tap **Jack In**, then tilt it to steer. Use **CAL** whenever the neutral angle needs to be recentered.

## Controls

- **iPhone:** Core Motion device-attitude tilt
- **Simulator:** Drag on the arena as a pointer-control fallback
- **Goal:** Collect `A`, `B`, and `C`, then enter `EXIT`
- **Hazard:** Lose one life, three seconds, and respawn at the latest checkpoint

The iPhone app uses SwiftUI and SpriteKit. Both versions draw the arena and moving pieces in code. The title art and backdrop live in [simulator/](./simulator) as `neon-marble.png` and `horizon.jpg`. Xcode bundles those same files for offline play.

## Layouts and seeds

The title screen previews the actual maze. Tap **Shuffle** to try another layout or **Jack In** to play the one shown. To play a favorite again, tap **Enter Seed** on the start or results screen and type its seed. Any word of up to eight letters and numbers works too. After a run, **Replay This One** repeats the same layout.

Tap the star next to a seed to save it. **Favorites** shows every saved layout as a small map; tap one to play it. Favorites are stored on the device.

Layouts are generated in `NeonMarble/Level.swift` and checked so that every uplink and the exit can be reached. Changing the generator changes what existing seeds look like.

## Browser simulator

The repository includes a dependency-free browser build under [`simulator/`](./simulator).

From macOS or Linux:

```sh
cd neon-marble
python3 -m http.server 8080 --directory simulator
```

Open <http://localhost:8080>. Use drag controls, WASD/arrow keys, or tap **GYRO** on a supported mobile browser. The simulator has the same layouts, seeds, favorites, and graphics as the iOS app, so a seed from one works in the other. Favorites are stored in the browser.

`simulator/level.js` is a port of `NeonMarble/Level.swift`. Change both together, or the same seed will give different layouts.

The `pages` GitHub Actions workflow publishes the contents of `simulator/` through GitHub Pages after each push to `main`.

## Vortex pull and debug controls

Pink vortexes pull the marble toward their centers within 105 arena points. The pull grows quadratically as you approach the damage radius, up to 6% of the original full steering acceleration. Walls block it. Overlapping vortexes share the same cap, and respawns get one second without pull.

- **Browser** — Open <http://localhost:8080/?debug=1> with the server above. Adjust sliders beside the game on wide screens. On smaller screens, **Tune** pauses the run until you close the panel. **Replay seed** starts the same layout from the beginning. **Show pull radius** draws distance guides, including areas shielded by walls.
- **iPhone** — Run the Debug configuration in Xcode. Tap **Tune** on the title or pause screen, adjust the sliders, then tap **Done**. Resume the run or use **Reboot** to compare settings on the same layout.

Debug settings save locally. **Reset defaults** restores the original slider values. The normal browser URL and iPhone Release build always use the defaults.

| Setting | Default | Effect |
| --- | ---: | --- |
| Acceleration | 100% | Changes steering force for every control method. |
| Sensitivity | 100% | Scales tilt and drag input outside the dead zone. |
| Dead zone | 0% | Ignores a fraction of analog travel around neutral. Keys are unaffected. |
| Rolling resistance | 100% | Changes how quickly the marble coasts to a stop. |
| Wall bounce | 15% | Controls rebound on impact. |
| Vortex pull | 6% | Sets maximum inward acceleration. Set to zero to disable it. |
| Pull radius | 105 pt | Sets the distance from each vortex center where the pull starts. |

Run the physics checks from the repository root with `node --test tests/physics.test.js`.

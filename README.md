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

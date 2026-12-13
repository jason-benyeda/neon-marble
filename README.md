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

The project uses SwiftUI and SpriteKit with no third-party dependencies or external assets.

# HeadsUp iOS prototype

## Open and run

Open `HeadsUp.xcodeproj`, select the **HeadsUp** scheme and an iPhone simulator or connected iPhone, then Run. Command line simulator build:

```sh
xcodebuild -project HeadsUp.xcodeproj -scheme HeadsUp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO build
```

Run the pure logic tests:

```sh
xcodebuild -project HeadsUp.xcodeproj -scheme HeadsUp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
```

On a LiDAR iPhone, grant camera permission and verify live depth/coverage and left/right orientation before treating the sensor path as demonstrated. A simulator cannot provide live scene depth. The currently attached iPhone is offline, so real-device depth and orientation remain **NOT VERIFIED**.

## Code boundaries

- `HazardLogic.swift` is pure Swift. It accepts a timestamped 3×3 sample and provides deterministic states for tests.
- `DepthProvider` owns `ARSession` on the main actor, samples depth at up to 10 Hz, locks pixel buffers, and reads using actual row strides. Each `DepthSnapshot` retains RGB, depth, confidence, intrinsics, orientation, display transform, and the originating timestamp together; a future query must hold that snapshot rather than consult a later frame.
- `DiagnosticsView` and `AlertController` run on the main actor. `DepthProviderDelegate` is the stable diagnostics callback. Query work should accept an immutable `DepthSnapshot` and should not retain `ARFrame`.
- The current prototype samples medians per coarse grid cell and requires adjacent central-column near cells. It does not yet implement image/depth box transforms or a connected-pixel cluster detector.

The app is portrait-only and contains camera/local-network usage descriptions. Network lookup is not wired in this scaffold; the local warning path has no backend dependency.

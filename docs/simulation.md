# iOS sensor simulation

`-simulateSensors YES` replaces only the AR sensor source with generated input. It produces a synthetic chair-like RGB frame with Core Graphics and a synthetic depth/confidence map: a near patch approaches over six seconds against a far background, while a narrow right edge has confidence zero. Fixture intrinsics and both buffers are retained together in the existing `DepthSnapshot`; Find uses the normal upright JPEG encoder (at most 640 px), HTTP controller, strict validator, box mapper, depth sampler, and bounded speech formatter. No photos are used or saved. Every SessionLog record contains `mode: simulated`, and the screen displays **SIMULATED SENSORS**.

The simulation is useful for checking wiring between software components and repeatable hazard-state transitions. It does not prove LiDAR behavior, camera alignment, detector accuracy for real objects, distance accuracy, speech usability, network behavior on a phone, accessibility, or any real-world hazard performance. Even when the live backend is selected, the submitted picture remains synthetic and the entire run is simulated.

## Run and collect evidence

Start the live detector in a separate terminal (weights must already be available):

```sh
cd backend
DETECTOR_MODE=live HOST=127.0.0.1 PORT=8020 /Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python app.py
```

Then from the repository root, boot iPhone 17 Pro, build and install, launch with sensors simulated, and invoke the same Find path automatically after six seconds. This avoids requiring GUI interaction; the `-autoQuery` hook is also available on a real device. Save screenshot and JSONL SessionLog evidence under `artifacts/simulated/`:

```sh
set -eu
DEVICE='iPhone 17 Pro'
UDID="$(xcrun simctl list devices available | awk -F '[()]' '/iPhone 17 Pro \(/ {print $2; exit}')"
OUT="$PWD/artifacts/simulated"
mkdir -p "$OUT"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcodebuild -project ios/HeadsUp.xcodeproj -scheme HeadsUp -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath /tmp/headsup-sim-derived CODE_SIGNING_ALLOWED=NO build
APP="/tmp/headsup-sim-derived/Build/Products/Debug-iphonesimulator/HeadsUp.app"
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch --terminate-running-process "$UDID" org.headsup.prototype -simulateSensors YES -backendURL http://127.0.0.1:8020 -autoQuery chair -autoQueryDelay 6 -autoQueryRepeat 1 -autoQueryInterval 8
open -a Simulator
sleep 10
xcrun simctl io "$UDID" screenshot "$OUT/screenshot.png"
APPDATA="$(xcrun simctl get_app_container "$UDID" org.headsup.prototype data)"
cp "$APPDATA"/Documents/headsup-*.jsonl "$OUT/"
```

The app log can be inspected with `cat artifacts/simulated/headsup-*.jsonl`; query events and frame events must retain `"mode":"simulated"`.

To use the explicit mock detector instead, start the backend with `DETECTOR_MODE=mock` and change the launch URL to `http://127.0.0.1:8020`. The mock intentionally returns no detections, so that run verifies the validated empty-result path only. Label evidence with the detector mode and retain the generated screenshot/log as simulated evidence.

`-autoQuery <label>` enables unattended queries through the exact button handler, with `-autoQueryDelay <seconds>` (default 6), `-autoQueryRepeat <n>` (default 1), and `-autoQueryInterval <seconds>` (default 8). `-backendURL <url>` overrides the saved URL for that launch. Query events include `trigger: auto` and `mode: device` or `mode: simulated`. Device self-tests use the latest real ARFrame snapshot after the delay; they do not synthesize or persist camera images.

For a connected, provisioned iPhone, pass the same arguments to `devicectl` (replace the device identifier and URL for the trusted local network):

```sh
xcrun devicectl device process launch --device <device-identifier> org.headsup.prototype -autoQuery chair -autoQueryDelay 6 -autoQueryRepeat 2 -autoQueryInterval 8 -backendURL http://<backend-host>:8020
```

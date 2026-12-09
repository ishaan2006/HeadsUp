<div align="center">

# HeadsUp

### Obstacle awareness through iPhone LiDAR and a wearable ultrasonic sensor

[Demo guide](docs/demo.md) · [Hardware and wiring](docs/hardware.md) · [Device trials](docs/test-matrix.md)

<img src="artifacts/simulated/screenshot.png" width="320" alt="HeadsUp simulator running with generated sensor input">

<sub>Simulator capture with generated sensor input. Hardware measurements appear below.</sub>

</div>

I built HeadsUp around two independent sensing paths. An iPhone turns scene depth into directional audio cues. An Arduino belt measures range and drives its own buzzer, so losing the phone connection leaves the belt working. Bluetooth lets a belt event request an object lookup from the phone.

```mermaid
flowchart LR
    L[iPhone LiDAR] --> D[Depth grid] --> A[Directional audio]
    U[Ultrasonic sensor] --> B[Arduino Uno R4] --> Z[Belt buzzer]
    B -. BLE lookup trigger .-> I[iPhone]
    I -->|Camera frame| F[Flask detector]
    F -->|Bounding boxes| I
```

## On the bench

| Trial | Observed behavior |
|---|---|
| Disconnect the phone | The belt continued sensing. Its Bluetooth link reconnected automatically when the phone returned. |
| Stop the detector service | The iPhone continued processing depth. |
| Send six lookup requests from the phone over USB networking | All six returned HTTP 200 in **88–233 ms**. The phone faced the ceiling, so this trial measured transport and response time. |
| Remove the ultrasonic echo | Firmware reported an uncertain reading. Microphone recordings captured the buzzer tone and four alert rhythms. |

[Hardware and pinout](docs/hardware.md) · [Device test matrix](docs/test-matrix.md) · [Demo guide](docs/demo.md)

HeadsUp is a bench research prototype. Mobility use requires a white cane, guide dog or other established aid. Keep demonstrations away from stairs, roads and traffic, and use sighted participants without blindfolds.

## System design

| Unit | What it does | Needs network? |
|---|---|---|
| `ios/` iPhone app | ARKit LiDAR scene depth, 3x3 grid, approach-risk states, tones/speech; optional handheld object lookup | No for hazard alerts; LAN only for lookup |
| `backend/` Flask detector | `GET /health`, `POST /detect` (JPEG -> normalised boxes, no sentences) with a labelled mock mode and live YOLO-World | Trusted LAN only |
| `belt/` Arduino Uno R4 WiFi | One HC-SR04, Grove buzzer + button, nonblocking state machine; independent of phone and Wi-Fi | No |

## Setup from a fresh Mac

### Backend (Python 3.11-3.13 recommended)
```sh
cd backend
python3 -m venv .venv && source .venv/bin/activate
python -m pip install -r requirements.txt
DETECTOR_MODE=mock python app.py                       # labelled mock, loopback only
DETECTOR_MODE=live python app.py                       # YOLO-World small; first run downloads weights (needs internet once)
HOST=0.0.0.0 PORT=8000 DETECTOR_MODE=live python app.py   # to let an iPhone on the same trusted Wi-Fi reach it
curl -fsS http://127.0.0.1:8000/health
curl -X POST -H 'Content-Type: image/jpeg' --data-binary @some.jpg http://127.0.0.1:8000/detect
python -m unittest discover -s tests
```
Mock mode returns `objects: []` and a model string starting `MOCK`; it is never real detection. Find your LAN IP with `ipconfig getifaddr en0`; open `http://<ip>:8000/health` in iPhone Safari before debugging the app. Do not forward ports or expose this to the internet. Images are not stored.

### iPhone app (Xcode 26, LiDAR iPhone)
```sh
# simulator unit tests (no LiDAR in the simulator)
xcodebuild -project ios/HeadsUp.xcodeproj -scheme HeadsUp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
```
For a device: open `ios/HeadsUp.xcodeproj`, choose your Team under Signing (a unique bundle identifier may be needed), select the iPhone, Run, allow camera and local network. The app shows the 3x3 depth grid, a camera preview, and markers for logging. It writes numbers-only logs to the app's Documents folder; the optional "Save debug photos" switch (off by default) stores images on the phone only.

### Belt (Arduino Uno R4 WiFi + Grove Base Shield at 5V)
Wiring: sensor Vcc->5V, Gnd->GND, Trig->D9, Echo->D10; Grove buzzer on port D4; Grove button on port D2. Details and photo-verified labels: `docs/hardware.md`, `belt/WIRING.md`.
```sh
arduino-cli core install arduino:renesas_uno
arduino-cli compile --fqbn arduino:renesas_uno:unor4wifi belt/main
arduino-cli upload -p /dev/cu.usbmodemXXXX --fqbn arduino:renesas_uno:unor4wifi belt/main   # port from: arduino-cli board list
clang++ -std=c++17 -Wall -Wextra -Werror belt/tests/belt_logic_test.cpp -o /tmp/belt_test && /tmp/belt_test   # host logic tests
```
`belt/diagnostic` prints `t_ms,echo_us,range_cm,VALID|NO_ECHO` at 115200 baud; send `b` (steady-level buzzer) or `t` (2.7 kHz tone). A missing echo is reported as UNCERTAIN, never as a floor drop.

## Optional features (built after the core)
- **BLE belt trigger** (`belt/main_ble`, `ios/HeadsUp/BLE`): the Uno advertises "HeadsUp Belt"; the app links as a central, shows link state and freshness, and a belt double press (or serial `q` for testing) starts the same Find path. Belt alarms never depend on the link. `belt/main` stays the known-good non-BLE sketch. See `docs/ble.md`.
- **Sign reading** (`ios/HeadsUp/OCR`): "Read sign" runs Apple Vision text recognition offline on one frozen frame and speaks at most two short items (e.g. "Sign reads EXIT"). See `docs/ocr.md`.
- **Simulation and unattended device trials**: `-simulateSensors YES` runs the whole lookup path in the simulator with generated input (`docs/simulation.md`). On a real phone, `-autoQuery chair -autoQueryRepeat N -backendURL URL` and `-autoReadSign YES` run trials without taps; the `HeadsUpUITests` target accepts the Bluetooth/Local Network prompts on a device:
  ```sh
  TEST_RUNNER_HEADSUP_BACKEND_URL=http://<mac-ip>:8000 xcodebuild -project ios/HeadsUp.xcodeproj -scheme HeadsUp \
    -destination 'id=<device-udid>' -allowProvisioningUpdates DEVELOPMENT_TEAM=<team> \
    -only-testing:HeadsUpUITests/DeviceTrialUITests/testDeviceTrial test
  ```
- **Networking note**: the venue Wi-Fi used for development isolated clients, so the phone could not reach the laptop over Wi-Fi. A USB-connected iPhone can reach the Mac over the USB network link (the Mac's `169.254.x.x` address on the iPhone interface, e.g. `ifconfig en11`). For a wireless demo, use a network without client isolation (for example the phone's hotspot) and re-test.

## What is and is not verified (summary; the matrix is authoritative)
- Verified on real hardware: LiDAR depth and left/center/right mapping (partial); phone -> detector lookups over the USB link (6/6 HTTP 200, 88-233 ms); belt BLE link, belt-triggered lookup (injected trigger) and automatic reconnect; detector-down handling with depth continuing (R1); belt survives phone loss (R2); belt sensing, near-object, no-echo -> UNCERTAIN, mute, button polarity; buzzer tone and four rhythms recorded by microphone; on-device sign-reading pipeline (no sign in view).
- Not yet verified: any positive object or sign detection on the phone (it lay face-up at a ceiling), padded-obstacle approach (W2), 10-trial direction test (W3), walking floor tests (B1/B2), real double press, venue Wi-Fi path, door benchmark (D1-D3), battery run.

## Known limitations
One narrow-beam ultrasonic sensor cannot guarantee drop-off detection; "POSSIBLE_FLOOR_CHANGE" means only a repeated long valid range. The phone's screen faces the wearer when chest mounted, so object lookup is handheld. Door depth is omitted when unreliable. Thresholds are engineering starting values, not validated safety limits.

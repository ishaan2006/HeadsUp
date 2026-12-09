<div align="center">

# HeadsUp

### Obstacle awareness through iPhone LiDAR and a wearable ultrasonic sensor

[Demo guide](docs/demo.md) · [Hardware and wiring](docs/hardware.md) · [Device trials](docs/test-matrix.md)

</div>

<table>
<tr>
<td width="36%" align="center">
<img src="artifacts/simulated/screenshot.png" width="230" alt="HeadsUp simulator showing a 0.40 m near patch over a three-by-three depth grid">
<br><sub>Generated sensor input in the iOS simulator.</sub>
</td>
<td valign="middle">

### Two independent sensing paths

The iPhone divides LiDAR depth into a 3 × 3 grid and turns approaching obstacles into directional audio cues. The belt measures ultrasonic range and sounds its own buzzer. Both continue to work when the lookup service is offline.

On the bench, the belt returned **826 valid echoes in 826 readings** over 62 seconds with the sensor stationary. Median range was **136.5 cm**, with a standard deviation of **0.14 cm**. That measures repeatability in one position. The reflector and mounting angle were uncertain.

[Hardware measurements and wiring](docs/hardware.md)

</td>
</tr>
</table>

## How a lookup reaches the phone

The BLE connection carries a trigger. The phone supplies the image, sends it to the detector on the local network and maps the returned boxes onto its depth data.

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
| Stop the detector service | The iPhone processed 310 more depth frames and reported the lookup service unavailable in 29 ms. |
| Send six lookup requests from the phone over USB networking | All six returned HTTP 200 in **88–233 ms**. The phone faced the ceiling. Venue Wi-Fi failed all seven requests, consistent with client isolation. |
| Remove the ultrasonic echo | Firmware reported an uncertain reading. Microphone recordings captured the buzzer tone and four alert rhythms. |

[Full device test matrix](docs/test-matrix.md)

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

## Object lookup and sign reading

- **Belt trigger.** The optional BLE sketch advertises the Uno as “HeadsUp Belt.” A double press starts Find on the phone. Bench trials used an injected trigger and verified reconnection after link loss. [BLE protocol and trials](docs/ble.md)
- **Read sign.** Apple Vision reads one frozen frame offline and speaks up to two short items. The pipeline ran on the device with no sign in view. [OCR behavior](docs/ocr.md)
- **Simulator.** Launch with `-simulateSensors YES` to exercise the depth grid and lookup path with deterministic input. [Run the simulation](docs/simulation.md)

## Boundaries of the prototype

The single ultrasonic beam can flag a repeated long range. It cannot reliably identify a drop-off. The phone faces the wearer when chest-mounted, so object lookup is handheld. Positive object and sign detections on the phone, walking trials, and battery endurance remain open. The thresholds are bench settings. This prototype has no established mobility-safety performance. [Trial records](docs/test-matrix.md)

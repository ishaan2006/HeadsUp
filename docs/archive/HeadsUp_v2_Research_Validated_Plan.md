# HeadsUp v2 — Research-Validated System Architecture and Hackathon Implementation Plan

**Replaces:** *HeadsUp: System Architecture and Implementation Plan* (November 14, 2026)  
**Revision:** November 14, 2026  
**Status:** Implementation blueprint; timings and thresholds below are **engineering starting values, not validated safety limits**.  
**Design constraint:** Use the electronics already on hand. Purchase no electronics unless a specific test demonstrates a need. Three builders, approximately 15 hours assumed; revise the clock against the actual deadline.

> **Product claim and safety boundary:** HeadsUp is a *research/prototype wearable awareness aid* that explores supplementing a white cane. It is **not a navigation device**, stair-fall prevention system, or replacement for a cane, guide dog, orientation-and-mobility training, or a person's judgment. No hazard detector can establish that a direction is safe. Do not rely on it for real-world mobility or attempt real stairs, roads, traffic, or unsupervised blindfold walks for testing. Apple places comparable cautions on Magnifier Detection Mode [S1].

---

## 0. Executive decisions — what's different from the original plan

| Decision | v1 | **v2** |
| --- | --- | --- |
| High-level architecture | iPhone + backend + standalone belt | **Keep** three independent units; phone and belt continue when the detector/network fails |
| Ultrasonic sensor count | Two, including one spare | **One installed; no spare required** |
| Missing ultrasound echo | Three misses = drop-off | **Missing echoes = unknown / sensor unreliable**, not a verified drop-off |
| Arduino sketch | Blocking `delay()` buzzer patterns | **State-driven nonblocking buzzer**, bounded `pulseIn` acquisition, button debounce and alert cooldown |
| Calibration | Ten readings at power-up, possibly forever | Validate a stable baseline, timeout/fail gracefully, hold button to recalibrate; never auto-calibrate over a suspected drop |
| LiDAR ROI | Upper 60% + 3 broad zones + fifth percentile | Keep 3 coarse UI zones, **process small confidence-filtered connected regions** in an aim-calibrated walking corridor; show unknown data explicitly |
| Collision indicator | Single distance/velocity heuristic | **Approach-risk heuristic with timestamps, persistence, quality checks, hysteresis**, conservative wording; evaluate smoothed versus raw depth |
| "Clear" guidance | "Left is clear" | **Never make safety guarantees**; say "obstacle ahead"; optionally "more measured space on right" only when sufficiently observed |
| Find-object trigger | Tap top/bottom of chest-mounted screen | **Fix the physical contradiction:** rear camera must point forward, so screen generally faces the body. MVP: take phone into hand to query; BLE belt-button trigger is a stretch goal |
| Object distance | Median depth over any box | **Match the frozen image/depth geometry** and reject uncertain depth; **doorways need frame/edge-based ranging or no distance** |
| Detector | YOLO-World small unconditionally | Start with YOLO-World; **benchmark against YOLOE only after a reliable baseline** and keep the model with best *venue* performance [S9, S10] |
| Server logging | Save every JPEG automatically | **Metrics by default; photos saved only with explicit debug/participant consent** |
| Phone–Arduino link | Forbidden | **Optional BLE**, only after MVP; no dependence for local alarms [S6, S7] |
| Demo | Blindfolded teammate approaching hazards | **Sighted, supervised mock hazards**; blindfolding is not evidence of accessibility, avoid actual step-edge risk |
| Stretch goals | Train model, advanced features | Prioritize **offline on-device sign text OCR** or BLE button trigger based on measured need; no novelty for novelty's sake [S11] |

### Research conclusions that materially affect implementation

1. **ARKit's scene depth is aligned conceptually with the captured image, but resolution and orientation differ.** It supplies a confidence map; do not treat camera JPEG coordinates as depth indices without an explicit transform. Apple's display-transform and intrinsics docs are the starting points [S2–S4].
2. **Raw and smoothed depth are different signals.** `sceneDepth` is current-frame; `smoothedSceneDepth` averages multiple frames and may improve stability at a lag cost. Benchmark both rather than assuming the smoother one is better for collision timing [S2].
3. **A single HC-SR04 is a narrow-beam range finder, not a drop-off detector.** A 45° mount may struggle on reflective floors; range consistency, mount angle, and missed echoes must be measured on site. HC-SR04 documentation recommends >60 ms per measurement cycle [S5].
4. **The Uno R4 WiFi already has BLE**, and can use ArduinoBLE. Its on-board Wi-Fi and BLE cannot operate simultaneously, but the belt does not need Wi-Fi. The board is a 5 V microcontroller; check the shield switch [S6–S8].
5. **Apple already provides on-device OCR.** Reading EXIT/ROOM signs is a sensible no-new-hardware stretch feature; it is a better-scoped extra than model fine-tuning during a 15-hour event [S11].

---

## 1. Product behavior and scope

### MVP: four visible functions

| Function | Behavior | Execution | Connectivity |
| --- | --- | --- | --- |
| Upper-body obstacle warning | Warn when a *reliably observed* obstacle is approaching in the forward walking corridor; use simple tonal cues | Chest-mounted LiDAR iPhone | **Fully local** |
| Belt hazard prototype | Detect repeated short valid distances (possible low object), repeated long valid distances (possible floor change), and report sensor uncertainty separately | Uno R4 + one HC-SR04 + buzzer + button | **Fully local** |
| Find/describe object | On explicit user command, return a limited named-object description, direction, and distance **only when valid** | iPhone frame + local laptop detector | **Local LAN only**, no internet required after model setup |
| Test/diagnostics | Display and record validity, latency, detection states, and test outcomes | Phone dashboard, Arduino serial monitor, backend | Local only |

### Must-have interaction design

- Phone attached with **rear camera/LiDAR facing forward** and a stable, unobstructed field of view. The screen is likely inward/unreachable. **For v2 MVP:** obstacle monitoring is hands-free, while object finding is **on-demand handheld** (take phone out, tap, remount). Describe this honestly.
- For a genuinely hands-free object query, choose **one** optional trigger only if time permits: the **belt button using BLE** (best integrated option) or a verified short offline speech-recognition command (higher complexity, more microphone/audio risk) [S12]. Do not claim that an inaccessible touchscreen is hands-free.
- Main warning information must be audible or otherwise usable nonvisually; colors and on-screen overlays are for developers/judges. Keep phone tones short so environmental sounds remain audible.
- Sensor health uses three states: **READY / DEGRADED / UNAVAILABLE**. An unavailable reading must never become a "path clear" signal.

### In scope after MVP (ordered)

1. **BLE belt event → phone query + live belt-status dashboard**; the belt's buzzer must still work when BLE disconnects.
2. **On-device text recognition** (`VNRecognizeTextRequest`) for EXIT and room signs from an explicit request; possibly combine with backend detections [S11].
3. Model comparison on an intentionally held-out venue photo set; only swap detector if it *actually* beats the baseline.
4. More accurate world-coordinate hazard heights / floor separation using ARKit camera pose if the simpler depth corridor shows a measured problem.
5. Offline Core ML object detector, a tiny classifier, or on-device speech *only if* schedule and hardware allow.

### Explicitly out of scope

- Replacing a white cane or guaranteeing mobility safety; real stairs and unsupervised testing.
- Outdoor routes, GPS navigation, crosswalk detection, traffic, glass safety promises.
- Extra camera, always-on cloud inference, account system, database, live video upload, custom PCB, motors, mandatory Bluetooth link.
- Training or fine-tuning models without a demonstrated baseline failure and remaining time.

---

## 2. Hardware inventory, physical arrangement and wiring

### Electronics already available

| Hardware | Count | Deployment | Confidence |
| --- | ---: | --- | --- |
| Arduino **Uno R4 WiFi** | 1 | Belt controller | Confirmed by printed rear label in supplied photo |
| Grove base shield | 1 | Arduino shield | Confirmed by photo; check orientation and 5 V selector |
| HC-SR04-like four-pin ultrasonic sensor | 1 | Belt range measurement | Confirmed by photo; verify pin labels |
| Grove-style buzzer module | 1 | Belt audible alarm | Appears present; verify silkscreen and do a beep test |
| Grove-style button module | 1 | Mute / recalibration, optional query | Appears present; verify with digital input test |
| Grove cables | ~3 | Modules to shield | Visible |
| Jumper wires | Multiple | Sensor to exposed header / breadboard | Visible; verify **four compatible female sensor ends** and shield/header ends |
| Mini breadboard | 1 | Fallback if direct wiring is insecure | Visible |
| USB-C cable and power bank | 1 each | Programming and mobile power | User confirmed |
| Logitech webcam | 1 | **Not needed** if iPhone camera works | Visible in original group photo |
| iPhone with real rear LiDAR + Mac/Xcode + backend laptop | To verify exact models | Phone and detector | Assumed by original plan; first-hour confirmation gate |

**No electronics purchase recommended.** The only plausible consumables are tape, Velcro, cardboard/foam spacer, a secure strap, and cable ties if you have none. A loose sensor mount is a greater near-term risk than having only one sensor.

### Electrical map (Uno R4 WiFi; keep original pin contract)

| Device | Connection | Note |
| --- | --- | --- |
| HC-SR04 VCC | Shield / Uno **5V** | Shield power selector: **5 V**, not 3.3 V |
| HC-SR04 GND | **GND** | Share controller ground |
| HC-SR04 TRIG | **D9** | Female end on ultrasonic module's male pin |
| HC-SR04 ECHO | **D10** | Uno R4 GPIO are 5 V; no divider required for standard HC-SR04 |
| Grove buzzer | Digital Grove **D4** port | Use module's signal pin corresponding to D4; test with short beep |
| Grove button | Digital Grove **D2** port | Genuine Grove button normally reads HIGH when pressed [S8] |
| Power | **USB-C** from data cable or 5 V USB power bank | Test cable data and power bank sustained operation |

Before powering: **read labels, do not infer VCC/TRIG/ECHO/GND from position**. Confirm no exposed conductors touch, the shield is aligned, and the sensor is physically secure. Do not attach a second power source to VIN/barrel while USB-powered. Grove Base Shield pin/voltage details: [S8].

### Recommended geometry

- Mount the sensor around belt height, facing forward and down. **Start at 45° below horizontal** and record real readings from the event floor; compare ~40°, 50°, and 60° only if 45° is unreliable.
- At a sensor height of 1.0 m on a flat geometric ray, idealized floor slant range is `1/sin(tilt)` m and forward intersection is `1/tan(tilt)` m. These are **geometry estimates, not guaranteed HC-SR04 detections**:

| Angle below horizontal | Ideal range to level floor | Ideal forward floor intersection |
| ---: | ---: | ---: |
| 40° | 1.56 m | 1.19 m |
| 45° | 1.41 m | 1.00 m |
| 50° | 1.31 m | 0.84 m |
| 60° | 1.15 m | 0.58 m |

- Mount from a cardboard wedge with tape or a tie, firmly enough that normal walking does not rotate it. Keep the ultrasonic transducers fully exposed; dress wires against the belt so the connector cannot pull off.
- The **single sensor measures one beam**. It cannot guarantee coverage of both feet, distinguish every small curb, know the difference between a hole and missing echoes, or measure the entire approach area.
- If downward readings remain poor after 2–3 angles, **re-scope the belt to forward near-obstacle sensing** (with an honest demo description), rather than inventing a reliable drop-off signal.

---

## 3. System architecture and contracts

```mermaid
flowchart LR
  subgraph PHONE["iPhone — offline hazard alerts"]
    A["ARKit RGB + LiDAR"] --> B["Frame sync + confidence filter"]
    B --> C["Corridor / obstacle clusters"]
    C --> D["Approach risk + alert controller"]
    A --> E["Freeze one RGB/depth/intrinsics snapshot"]
    D --> F["Phone tones / short speech / debug"]
  end
  subgraph SERVER["Laptop — optional LAN inference"]
    H["Flask /detect"] --> I["YOLO-World baseline or measured winner"]
  end
  E -->|"JPEG; explicit user request"| H
  I -->|"boxes + confidence only"| J["Phone maps box to saved depth"]
  J --> F
  subgraph BELT["Belt — independent power"]
    K["HC-SR04"] --> L["validity + baseline + state machine"]
    M["Grove button"] --> L
    L --> N["Grove buzzer"]
  end
  L -. "optional BLE events after MVP" .-> F
```

### Frozen REST contract, same shape as v1

**`GET /health`** → minimum `{"ok":true,"classes":["door",...]}`; additional optional fields `model`, `version` and `ready`. Model initialization must finish before `ready=true`.

**`POST /detect`**

- `Content-Type: image/jpeg`; raw JPEG **upright** and **longest side ≤640 px**.
- Response normalized (0..1) **center-format** boxes relative to the **exact submitted JPEG**, with the same top-left origin. Return an empty list if no confident detections.
- Return model elapsed time `ms`; phone also measures total round-trip time and uses a **3 s timeout**.
- Keep endpoint outputs deterministic and strict. Never generate a reassuring sentence in the backend.

```json
{
  "objects": [
    {"label": "door", "conf": 0.81, "cx": 0.70, "cy": 0.45, "w": 0.20, "h": 0.60}
  ],
  "ms": 84
}
```

**Image/depth synchronization is a nonnegotiable contract within iOS:** save `capturedImage`, depth pixel buffer, confidence, camera intrinsics, orientation/crop transform, and timestamp as **one frozen snapshot** for each query. Do not apply a returned bounding box to the **current** AR frame 0.5–3 seconds later. Map submitted-JPEG boxes backward through the actual crop/rotation/resize transform into image/depth coordinates. Use a side-covering test to establish correct left/right orientation. ARKit's image and depth use different resolutions [S2–S4].

**Service failure states:** network unavailable → "Object lookup unavailable"; no confident detection → "I couldn't identify that object"; class found without defensible depth → speak the class and direction **without a distance**. These are distinct outcomes.

**Privacy/security:** connect only on a controlled local network, never publicly expose port 8000 or forward ports. In normal mode don't persist photos or raw audio. Make test-image capture an explicit opt-in and delete after review; ask permission before recording people. Add iOS camera/local-network descriptions; check App Transport Security for the **actual OS and LAN hostname/IP**, using the narrowest feasible exception [S13].

### Repo layout and parallel-agent ownership

```text
headsup/
  ios/                    # Owner 1: ARKit, interface, speech, API client, optional BLE
  backend/                # Owner 2: Flask service, pretrained detector, photos/benchmarks
  belt/                   # Owner 3: Uno R4 sketch, wiring, mounts, validation
  docs/
    api.md                # shared, frozen HTTP contract and transforms
    hardware.md           # annotated pinout, angle observations, module verification
    test-matrix.md        # results with timestamps; define pass/fail before testing
  samples/                # consented or non-person venue images; not all committed
  README.md
```

Team rules: an agent edits its own domain; make changes through short feature branches/PRs. No agent changes `docs/api.md`, pin constants, or shared response fields without owner agreement. Commit working checkpoints at each phase gate, keep a known-good demo commit, and favor small measurable changes over large refactors.

---

## 4. iPhone application — offline collision/obstacle awareness

### Core modules

| Module | Responsibility |
| --- | --- |
| `DepthProvider` | Own `ARSession`; emit time-stamped RGB, depth, confidence, camera state |
| `GeometryMapper` | Crop/orientation/depth coordinate mapping; project to approximate bearing |
| `HazardEstimator` | Define forward corridor, evaluate valid connected obstacle regions, maintain approach history |
| `AlertController` | State machine, acoustic patterns, haptic experiment, speech priority |
| `ObjectQueryController` | Freeze snapshot, POST JPEG, map valid detected boxes to stored depth, format speech |
| `DiagnosticsView` | Big READY/DEGRADED/UNAVAILABLE, ranges, depth quality, request status, developer controls |
| `BeltBLEBridge` | **Optional only**; subscribe to belt state and receive query button event |

### Initial proof, then smarter risk estimator

**Proof gate first:** install a blank iPhone app on the actual device; `supportsFrameSemantics(.sceneDepth)` must be true; print several changing depth values, show a valid confidence/coverage percentage, and verify a side covered by a hand maps to the correct on-screen side. Do **not** begin with object detection or BLE if this fails.

**MVP estimator (workable within hackathon):**

1. Request ARKit scene depth; optionally request smoothed scene depth separately. Use `ARDepthData.depthMap` (float meters) and `confidenceMap`, reading bytes with the actual pixel-buffer stride [S2–S3].
2. **Lock portrait for the demo**. Set a secure forward chest mount; record pitch at startup. Define a central walking-corridor region and upper/torso hazard area; use visualization to tune it. An arbitrary "upper 60%" is only a bootstrap, not a stable world-height test.
3. Reject NaN, infinity, zero, out-of-range, low-confidence, and stale samples. Suggested working depth interval **0.35–4.0 m**, then measure real device coverage. Track the *fraction* of usable pixels in every region; low coverage = **unknown**, not infinity/clear.
4. Divide into a **3×3 analysis grid** but preserve **left / center / right** in the spoken output. For each subregion, identify spatially connected groups of consistently near-depth pixels; reject tiny speckles and inconsistent-depth clusters. Threshold cluster size **by observed data**, not hard-coded sensor pixel count alone.
5. Keep the nearest qualifying central-corridor cluster's robust distance (median or low quantile within the cluster); smooth over time. Require a persistent region over at least **2–3 processed frames** before caution; clear after additional frames (hysteresis).
6. Use **real frame timestamps** in a 0.3–0.6 s sliding interval to estimate *relative* closing rate. A positive, reliable rate + distance suggests time to approach; this is an **approximation**, not a collision prediction guarantee. Define severity: suggested `caution TTC < 3s` and `urgent TTC < 1.5s`, with minimum positive closing rate ~0.2 m/s and tune using safe approaches. Distances without a credible closing rate should **not** automatically announce imminent collision.
7. Distinguish: `TRACKING`, `CAUTION`, `URGENT`, `SENSOR_UNCERTAIN`, `PAUSED`. Handle interrupted AR sessions and lost frames. Stop any stale warnings after the measurement becomes unavailable, but give a distinct brief "sensor unavailable" cue.
8. Rate-limit speech to state transitions; send fast repeating tone for continuing urgent approach. Only speak a direction if trustworthy measurements support it. **Never say "left is clear"**.

**Do not overbuild on day one:** full semantic free-space mapping, plane reconstruction and world-coordinate obstacle heights are interesting only after you have repeated safe tests. A small cluster-based corridor is a realistic first implementation.

### Timing and usability

- Begin at **10 Hz processed depth** for CPU/thermal headroom, even if ARKit provides frames more often; measure lag under real wearing conditions.
- Keep iOS app foreground, awake for the demo (`isIdleTimerDisabled`) and explain this limitation. Avoid assuming ARKit camera capture will reliably run while backgrounded or locked.
- Audio first; supplementary haptics only after a wearer can actually perceive them through the mount. Use `AVAudioSession` intentionally so warnings are not accidentally muted by silent-mode behavior [S14]. Do not cover both ears with audio hardware.
- Use SwiftUI native accessibility labels, oversized high-contrast buttons for manual/dev mode, and VoiceOver-compatible controls. Depth debug overlay is visual **developer information**, not an accessibility output.

### Find-and-describe: camera/depth alignment and uncertainty

1. An **explicit handheld tap** captures a single coherent AR snapshot; freeze RGB+depth+intrinsics+transform+timestamp.
2. Rotate/crop/resize image to longest side ≤640 px; send JPEG. Preserve the exact transform to original AR camera coordinates.
3. Parse normalized boxes; for each accepted box, transform sample points to the saved depth map and use confidence-filtered *interior* pixels. For opaque objects (chair, person, trash can), compute a robust near-object distance; if coverage is low or the depth spread is large, omit distance.
4. **Door-specific fix:** a doorway often contains open space and distant background. Median depth across a whole door box can describe the room *beyond*, not the frame. Sample plausible left/right frame bands and compare consistency; if uncertain say "doorway slightly right" **without a numerical distance**.
5. Compute direction using the camera's calibrated intrinsics after mapping back to original camera coordinates, e.g. horizontal bearing `atan((x - cx_camera) / fx)` rather than assuming every `cx` maps to a constant horizontal FOV. Apple exposes intrinsics and display transforms [S3–S4].
6. Make responses short and bounded: "Chair ahead, about two meters"; "Doorway to your right; distance uncertain"; "I couldn't identify a door." Do not invent identities or navigating instructions.
7. Alerts interrupt an in-progress description. Network failure must **never** interrupt the LiDAR hazard pipeline.

---

## 5. Laptop object recognition — fast, falsifiable model selection

### Baseline and classes

- Start with **Flask + Ultralytics YOLO-World small**, load pretrained weights at process startup, call `set_classes` once [S9]. Confirm the model is downloaded *before relying on no internet*.
- Starting prompts: **doorway, door, person, chair, table, trash can, exit sign, stairs**. Some categories, notably doors and exits, may not be reliable in zero-shot inference; **measure**, don't assume.
- Model returns bounding boxes/confidence only. No remote LLM, captions invented by a model, or sentences from Flask. End-to-end object descriptions are written on the phone from structured evidence.

### 30–60 minute benchmark, if baseline runs

Prepare at least **10 varied venue photos** covering the most important target, particularly doors/doorways, plus some negatives. Use one portion for prompt choice and **hold out** several images to check that you haven't tuned exclusively to the examples you saw. Compare:

1. YOLO-World small with simple prompts and modest confidence threshold (~0.25 as a start).
2. Reworded classes (e.g. "doorway" versus "door"), if the first setup misses them.
3. **YOLOE lightweight checkpoint**, *only if* startup/download/inference works on the available laptop. YOLOE supports open-vocabulary detection and segmentation; some checkpoints download a text encoder on first class-setting run [S10].

Log per-class hits, false positives, timing, initialization duration, and test-photo processing success. Do **not** assume YOLOE is better: select the model actually reliable on your machine and your venue. Maintain the exact `/detect` output throughout model swaps.

### Networking, privacy, fallback

- Phone and laptop on a trusted hotspot/LAN. Verify from **iPhone Safari** that `http://<laptop-LAN-IP>:8000/health` succeeds; phone hotspot connectivity should be *tested*, not assumed. Verify firewall, bind address, ATS configuration. Port 8000 should not be exposed to internet.
- Record request timing and classifications by default. Only save raw JPGs in explicitly enabled test/debug mode with consent.
- If in-room inference takes >3 seconds for most images: lower input resolution/prompt count, test a smaller checkpoint, or prewarm backend. A failed query gives "Object lookup unavailable", while autonomous hazard alerts continue.
- Never use an unmarked prerecorded detection response to simulate a live success. A demo fallback can be a **clearly labeled prerecorded result**.

---

## 6. Arduino belt — one sensor, robust state machine

### Wiring and first-hour proof

First upload a minimal sketch printing **timestamp, echo duration, range_cm, and `VALID/NO_ECHO`** over serial. Test at 45° and 60° on **actual floor material**, while standing still and walking gently. Run two buzzer tests and a button HIGH/LOW test. Stop here if the sensor doesn't produce sufficiently stable readings.

### Detector logic (all thresholds provisional)

- **Sampling cadence:** 70–85 ms, respecting the HC-SR04's >60 ms recommended cycle [S5]. A bounded `pulseIn` call (e.g. ≤20–25 ms max wait) still blocks briefly during acquisition; the **beep and control state machine must not block** with `delay()`. If time allows, use an interrupt/edge-driven echo state machine, but this is not mandatory.
- **Startup:** require 12–15 **valid** readings on still level ground with a timeout. Baseline = median of valid readings after outlier rejection. Check variation/median absolute deviation; refuse calibration if measurements are unstable or mostly missing. Give **two short ready beeps** only after success; otherwise a distinct fault cue, not an infinite wait.
- **Filter:** maintain last 5 valid samples for median / quality; **do not silently replace a missing echo with the last good reading** when deciding sensor availability. Track a separately rolling valid-read percentage.
- **States:** `CALIBRATING`, `READY`, `POSSIBLE_NEAR_OBJECT`, `POSSIBLE_FLOOR_CHANGE`, `UNCERTAIN`, `MUTED` (mute is an overlay; detection continues). Use repeated consistent evidence + entry/exit hysteresis.
- **Provisional valid-read thresholds:** short reading <0.7 × baseline may indicate obstacle; long *valid* reading >1.3 × baseline may indicate possible change in floor geometry. Both require temporal confirmation; tune from actual tape-measured floor readings and trial objects, not from one example.
- **Missing echoes:** 3 consecutive failures (or low rolling valid percentage) = `UNCERTAIN`; emit a **distinct limited fault pattern**, never label it a confirmed drop-off. A genuine floor gap may also cause missing echoes, so **you cannot promise detecting it**.
- **Event cooldown:** don't repeat the same buzz continuously; start with ~2 seconds and test whether this obscures successive hazards. Important events can retrigger after a sustained state change.
- **Button:** short press toggles buzzer mute. Long press ~3 s forces re-calibration **only while the user is stationary on confirmed flat ground**. If BLE is implemented: double press triggers on-demand phone query. The button must be debounced with edge detection; its long/double actions must not accidentally toggle mute.
- **Data record:** serial CSV or text records `t_ms,raw_cm,baseline_cm,valid_pct,state,button,muted`; add `angle`/floor type manually in test matrix.
- **Power-on:** test both USB computer and USB power bank; confirm the bank doesn't shut down automatically during 10–15 minutes of low-current operation.

### Audible vocabulary and priority

| Belt state | Buzzer output | Spoken claim (if optional BLE) |
| --- | --- | --- |
| Calibrated and ready | Two short chirps once | "Belt sensor ready" |
| Repeated short valid distance | Three brief chirps, spaced | "Possible low obstacle" |
| Repeated long **valid** distance | One sustained chirp, rate-limited | "Possible floor change" |
| Too many missing/unstable echoes | Distinct double-chirp fault pattern | "Belt sensor uncertain" |
| Muted/unmuted | Short confirmation if unmuting; show status in serial | "Belt muted" if linked |

Keep all audio patterns differentiable by **rhythm**, not pitch. Verify the Grove buzzer type, output volume, and actual module signal pin [S8].

### Physical limitation / honest contingency

The geometry-based floor intersection may be ~0.6–1.0 m ahead at belt height, **not a guaranteed warning time**. Floor reflectivity, body sway, clothing obstruction, moving orientation and ambiguous echoes can defeat the measurement. Never portray a missing echo as validated detection of a stair edge. Test with a **stationary adjustable surface model**, safe mock ledge or sighted experiment before trying any moving approach. If false alerts dominate or a mock edge is missed: adjust angle/thresholds; if it remains poor, change belt demo to simpler **forward near-range obstacle detection**. The upper-body LiDAR and object-finding remain useful independent features.

---

## 7. Optional BLE integration — a real, hardware-free stretch

**Why:** iPhone rear camera faces forward in its chest mount and screen is difficult to reach. The Uno R4 WiFi has BLE; a belt button can provide a more useful accessible query trigger than a hidden touchscreen [S6–S7].

**When:** only if all three original subsystems pass their phase-2 tests and enough time remains. Do not let BLE delay the working demo.

**Roles:** Uno R4 peripheral (`ArduinoBLE`); iPhone central (`CoreBluetooth`). One custom GATT service with two small notify characteristics and one optional write characteristic:

```text
Service: HeadsUpBeltService (custom stable UUIDs)
  state      notify/read:  uint8 {ready, near, floor_change, uncertain, muted}
  button     notify:       uint8 {find_object, recalibrate_done}
  heartbeat  notify/read:  uint32 milliseconds since boot (or timestamp counter)
```

**Behavior:** a double press emits `find_object` and phone queries the current camera snapshot **without requiring access to the screen**. Bell/buzzer decisions still happen locally on Uno. Phone displays "belt linked" and a freshness age; silence/stale BLE data means **belt link lost**, not **belt sensor safe**. On disconnect, the belt continues local alerts and the iPhone continues local LiDAR warnings. A paired iPhone may have its own hotspot link to the backend; Uno BLE uses no Wi-Fi. No dependence on iOS background processing; demo with app foreground. Request iOS Bluetooth permission if built. Test packet loss and reconnection before presenting.

**Cut criterion:** no working connection + button event within a short, pre-agreed spike (e.g. 45 minutes) → revert immediately. The direct manual query remains an explicit fallback.

---

## 8. Accessibility, language, failure handling and user research

- Consistent short acoustic vocabulary, minimal spoken messages, and an obvious *pause/stop* action accessible in handheld mode. Avoid constant chatter, excessive volume, or tying up both ears.
- **Avoid "safe", "clear path", "stairs detected", or "turn now"** unless evidence supports the precise narrower statement. Preferred: "Possible obstacle ahead"; "Possible floor change"; "Belt sensor uncertain"; "Doorway slightly right; distance unavailable".
- Visible developer mode: sensor confidence, selected corridor, current alert state, measured relative approach, backend age, and BLE age. User mode: accessible status and few clearly labeled actions.
- Record direct feedback from a blind or low-vision user **only if voluntarily available**, with informed consent and ideally support from an orientation-and-mobility professional. Do not substitute blindfold experiments or fabricate user testing.
- Tests involving falls, head-height objects, steps, stair edges or traffic are **sighted, controlled, and spotter-supervised**. Test with padded mock hazards or adjustable cardboard targets, not actual stair descent.

---

## 9. Quantitative test matrix and acceptance gates

These are **hackathon goals**, not certified performance or guarantees. Register scenarios before tuning; count **all trials**, including failures.

| ID | Test | Method | Prototype target / observation |
| --- | --- | --- | --- |
| G1 | iPhone ARKit proof | Actual target iPhone, move padded object left/center/right | Scene depth + confidence live; orientation correct; no crash |
| G2 | Ultrasonic proof | Still sensor at 45°/60° on venue floor | At least 80% valid readings over 60 s at **one** workable mount angle, or re-scope belt |
| G3 | Network proof | iPhone Safari → laptop `/health` | 5/5 requests succeed on intended LAN; no public internet needed |
| W1 | Low false alerts | Stand near wall 10 s, then walk past nonthreatening side object | No urgent buzz during stationary interval; record false triggers |
| W2 | Upper hazard | Sighted slow walk toward padded hanging box, spotter | Alert before contact on 4/5 controlled trials; record actual distance/latency |
| W3 | Corridor direction | Padded object left/center/right, 10 trials | Correct side on ≥8/10 **when sensor has adequate coverage** |
| B1 | Belt stable walking | 60 s flat walking on each floor surface | Aim 0 false *floor-change* warnings; log misses separately |
| B2 | Safe possible-floor-change mock | Static edge/step-like geometry or safe sighted mock | At least 4/5 if claimed; if not, remove drop-off capability claim |
| B3 | No-echo test | Obstruct/point away temporarily | Emits **uncertain**, not floor-drop claim |
| B4 | Manual calibration | Power-on + 3 s button hold on known flat ground | Calibrates, confirms, and recovers; no infinite boot loop |
| D1 | Door detection | Varied venue photos, separate test subset | ≥8/10 detections **if used in headline demo**; document false positives |
| D2 | Object direction/depth | 5 known chair/table target distances and bearings | Direction correct ≥4/5; range within 0.5 m ≥4/5 only when depth is valid |
| D3 | Door depth uncertainty | Open doorway showing distant background | Omits unreliable distance instead of confidently misreporting room depth |
| R1 | Lost laptop connection | Disable hotspot during active phone LiDAR test | Phone collision tones remain; query fails distinctly within timeout |
| R2 | Lost phone/BLE (if added) | Disconnect phone / BLE | Arduino local buzzer continues; phone marks belt link stale |
| R3 | Power / heat | Run 10–15 min on wearable battery | No resets, loose wires, shut-off or unusable heat |

**Testing log columns:** `trial_id, time, observer, device, angle_deg, surface, setup, expected, observed, outcome, latency_ms, range_cm, note, video_ref`; no identifying participant photos without consent.

### Go/no-go rules

- If LiDAR fails on the actual phone by **hour 1.5–2**: stop investing in a purported live LiDAR demo; present the remaining units honestly. Record3D is **not a substitute for a LiDAR scanner on an unsupported phone**.
- If no usable floor echoes at two mount angles during first 2 hours: switch belt demo to near-object detection.
- If the server misses doors repeatedly: reword prompts once; benchmark another model only if time; otherwise demo a class it actually detects. Never present a staged response as a real-time success.
- If BLE is not stable within its timebox: remove it, keep direct button/mute and handheld query.
- At freeze, every feature that can emit a **misleading safety claim** must be disabled or reworded.

---

## 10. Fifteen-hour build schedule — genuine parallelism

**Owner 1:** iOS and full rig behavior (Mac + LiDAR iPhone).  
**Owner 2:** Flask detector, model evidence, LAN, sample set (fastest laptop).  
**Owner 3:** belt board, physical mounting, buzzer/button, validation (other laptop).  
**All:** one shared `docs/api.md`, one test matrix, small committed phase checkpoints.

### Phase 0 — Hours 0–1.5: verify the dangerous assumptions

- **Owner 1:** project compiles/installs; camera permission; depth prints from *real device*; confidence and left/right orientation pass. Confirm rear camera faces forward in proposed chest attachment.
- **Owner 2:** hard-coded Flask `/health` and `/detect`; URL reachable on iPhone Safari; YOLO-World weights downloaded/prewarmed.
- **Owner 3:** verified pin labels; all wiring tests; 60-second sensor signal log at 45° (try 60° if unreliable); beep/button function; stable power bank.
- **All:** freeze JPEG/json and pin constants, mark unknown device/version/deadline/sponsor requirements.

**Gate:** if G1/G2/G3 fail, use explicit fallback; no parallel work assumes unverified hardware works.

### Phase 1 — Hours 1.5–4.5: autonomous cores

- **Owner 1:** 3×3 depth analysis + central corridor + confidence/connected-region filter; raw depth debug heatmap; warning tones and timeout behavior.
- **Owner 2:** working `/detect` behind original contract; sample photos and honest reliability log; correct orientation.
- **Owner 3:** nonblocking sound, median/filter + calibration with timeout, missing-echo uncertainty, debounced button, safe mounted prototype.

**Gate:** each subsystem independently demonstrable without waiting for another: iOS LiDAR warnings, serial/buzzer on Uno, curl image→boxes on backend.

### Phase 2 — Hours 4.5–7.5: join and correct geometry

- Freeze RGB/depth pairing on phone; send JPEG to detector, add bounded descriptions using *frozen* depth and correct bearing transform.
- One combined **sighted** hands-on run; validate mount orientation and loose cable issues; compare model outputs on actual images.
- Add big debug state readouts, laptop timeout and missing-sensor status.

**Gate:** real live query works in at least a few trials, hazard alerts survive network loss, single-sensor belt has an honestly characterized operating mode.

### Phase 3 — Hours 7.5–10.5: measurement-driven reliability

- Run test matrix, especially false alarms, door depth, side orientation, belt flat-floor stability, and power bank run.
- Tune a **small set of constants**, measure again. Do not add many simultaneous heuristics with no baseline.
- Make a known-good checkpoint/backup video of each independent subsystem.

**Gate:** no catastrophic false claim; repeatability shown in results, not anecdotes.

### Phase 4 — Hours 10.5–12: ONE stretch feature, or none

Choose based on observed need:
1. **BLE double-press to trigger phone query** if the mount/UI is the limiting factor and core works.
2. **On-device OCR EXIT sign** if detector is solid and BLE isn't worth the integration cost.
3. **Model A/B selection** if door detection is still limiting but a replacement can be tested quickly.
4. **Do nothing extra** and fix weaknesses if reliability is marginal.

Timebox the chosen spike. Failing stretch code must not corrupt the known-good MVP.

### Phase 5 — Final 3 hours: freeze, rehearse and submit

- No speculative model swaps or new libraries. Fix crashes and false claims only.
- Rehearse 2–3 **safe, sighted** runs; maintain video fallback (with honest labels).
- README: concise design diagram, own work/contributions, measured numbers, clear limitations, no fabricated blind-user endorsements.
- Charge phone and bank, verify Wi-Fi and USB, restart all three units cleanly, screenshot health diagnostics, photograph wiring, archive exact working git commit.

---

## 11. Recommended 90-second live demo

1. **10 seconds — the problem.** Cane checks the ground; overhead/upper-body obstacles may escape contact. HeadsUp is a *research supplement*, not a safety-rated substitute.
2. **25 seconds — chest LiDAR.** A sighted, supervised wearer approaches a padded torso/head-height mock obstacle. Phone gives increasing caution tone, then urgent tone. Overlay shows confidence/approach data.
3. **20 seconds — belt.** Demonstrate a validated **static mock floor change / low object** or, if floor test failed, honest forward range detection. Show distinct buzzer and uncertain-signal patterns.
4. **25 seconds — object lookup.** Remove phone briefly for manual tap **or** use the belt's BLE query trigger if implemented. Ask for chair/door; backend returns boxes; phone says bounded class/bearing/distance (omit unsupported doorway distance).
5. **10 seconds — degraded mode.** Disable laptop hotspot; phone LiDAR and Arduino alarms still work, object lookup reports unavailable. State what the system can't do.

**Judge answers:**
- **"Why not Apple's Magnifier?"** Apple already offers environment/door detection and explicitly warns against relying on it for navigation. Our exploration is **independent offline upper-body proximity cues combined with a physically separate experimental floor sensor**, and we do not claim superior safety [S1].
- **"Is it accurate on stairs?"** No validated claim. One narrow-beam HC-SR04 is unreliable on some surfaces, so we demonstrate only conditions we measured and clearly report misses.
- **"Why a laptop?"** Open-vocabulary object names are optional query functionality on a local network; fast offline hazard awareness does not require the laptop.
- **"Did blind people validate it?"** Only say yes if they actually participated voluntarily. Blindfolding a sighted teammate does **not** establish user validation.
- **"Why not a second sensor?"** A second sonar would expand sampling angles but not eliminate reflection/validity issues; one sensor is sufficient to investigate the core hypothesis in this prototype.

---

## 12. Risk ledger and priorities

| Risk | Effect | Prevention / fallback | Priority |
| --- | --- | --- | --- |
| LiDAR app doesn't run on selected iPhone | Entire phone awareness path blocked | Verify device + depth API *first*; re-scope honestly | **P0** |
| iPhone screen cannot be tapped while mounted | On-demand feature inaccessible | Handheld query for MVP; BLE belt double-press stretch | **P0** |
| Ultrasonic floor reflection gives no echo | Fake drops/poor detectability | Validate angle and floor; unknown state; re-scope to low objects | **P0** |
| App mixes frame coordinates | Wrong side/distance | Freeze frame; preserve exact rotation/crop; cover-one-side test | **P0** |
| Door box spans empty doorway | Wrong distance to far wall | Doorframe-specific valid depth or omit distance | **P0** |
| Blocking beep delays sensor reads | Slow/missed alarms | `millis()` state machine; bounded echo read | P1 |
| Movement shakes chest/belt mounts | False alarms | Secure wedge; pitch lock/health indicators; tune repeatability | P1 |
| Backend misses zero-shot door class | Wrong/missing label | Real-photo test, prompt selection, optional YOLOE A/B | P1 |
| Audio too quiet / fails silent mode | User cannot perceive alarms | Test AVAudioSession, speaker, haptics, controlled loudness | P1 |
| Lost network, BLE, or battery | Silent or misleading status | Independent alarms; stale link/fault indicators; full reboot test | P1 |
| Heat/performance + high-frequency processing | Jitter / lag | ~10 Hz analysis, performance logging, pause unnecessary rendering | P1 |
| User-privacy / unsafe demo language | Trust and ethical harm | No automatic photo saving; consent; simulated hazards; honest safety boundary | **P0** |

### Spending rule

**Budget: $0 on electronics until a measured bottleneck appears.** If anything additional is necessary, first prioritize secure mounting materials and strain relief. Do not buy an IMU, second sonar, motor, smart speaker, Raspberry Pi, camera or extra phone just because it is available. Only acquire a sensor upgrade after the baseline test proves precisely what measurement is missing and the schedule supports integrating it.

---

## 13. Technical reference links (checked November 14, 2026)

These references support hardware/API availability and documented behavior; the thresholds, architecture, and acceptance targets above are **our project recommendations**, not vendor-certified safety specifications.

- **[S1]** Apple, *Magnifier: Detection Mode* — supported features and explicit navigation disclaimer: https://support.apple.com/guide/iphone/magnify-information-iphe867dc99c/27/ios/27
- **[S2]** Apple, `sceneDepth` and `smoothedSceneDepth` / Apple ARKit point-cloud example: https://developer.apple.com/documentation/arkit/arconfiguration/framesemantics-swift.struct/scenedepth and https://developer.apple.com/documentation/ARKit/displaying-a-point-cloud-using-scene-depth
- **[S3]** Apple, `ARDepthData`, `confidenceMap`, and camera intrinsics: https://developer.apple.com/documentation/arkit/ardepthdata and https://developer.apple.com/documentation/arkit/arcamera
- **[S4]** Apple, frame `displayTransform`: https://developer.apple.com/documentation/arkit/arframe/displaytransform%28viewrotationangle%3Aviewportsize%3A%29
- **[S5]** HC-SR04 ultrasonic sensor documentation (5 V, limited beam, >60 ms measurement cycle): https://cdn.sparkfun.com/datasheets/Sensors/Proximity/HCSR04.pdf and https://www.darisus.de/Elektonikshop/Datenblaetter/ARDUINO/HC-SR04_Manual.pdf
- **[S6]** Arduino Uno R4 WiFi documentation (5 V board, ESP32-S3 BLE, Wi-Fi/BLE coexistence): https://docs.arduino.cc/tutorials/uno-r4-wifi/cheat-sheet
- **[S7]** ArduinoBLE officially supports Uno R4 WiFi: https://github.com/arduino-libraries/ArduinoBLE
- **[S8]** Seeed Grove Base Shield / button / buzzer: https://wiki.seeedstudio.com/Base_Shield_V2/ ; https://wiki.seeedstudio.com/Grove-Button/ ; https://wiki.seeedstudio.com/Grove-Buzzer/
- **[S9]** Ultralytics YOLO-World official guide: https://docs.ultralytics.com/models/yolo-world
- **[S10]** Ultralytics YOLOE official guide: https://docs.ultralytics.com/models/yoloe
- **[S11]** Apple Vision `VNRecognizeTextRequest` (on-device OCR): https://developer.apple.com/documentation/vision/recognizing-text-in-images
- **[S12]** Apple on-device speech recognition capability check: https://developer.apple.com/documentation/Speech/SFSpeechRecognizer/supportsOnDeviceRecognition
- **[S13]** Apple local network usage & App Transport Security: https://developer.apple.com/documentation/BundleResources/Information-Property-List/NSLocalNetworkUsageDescription ; https://developer.apple.com/documentation/bundleresources/information-property-list/nsapptransportsecurity/nsallowslocalnetworking
- **[S14]** Apple audio session configuration: https://developer.apple.com/documentation/avfoundation/configuring-your-app-for-media-playback

---

## Final decision

**Build the independent iPhone LiDAR hazard system, local JPEG→boxes→bounded-description backend, and single-HC-SR04 belt prototype first.** Treat *physical mounting*, *coordinate alignment*, *sensor uncertainty*, and *user-accessible triggers* as core engineering—not later polish. Add **one** meaningful no-new-hardware stretch (prefer BLE button query if reliable; otherwise offline sign OCR), then freeze. The best demo is the one that visibly and honestly works under repeated safe tests.

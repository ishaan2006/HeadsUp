# W-QA report — HeadsUp v2

Updated: 2026-11-14. Scope: source review of the integrated `ios/`, `backend/`, `belt/`, README/docs and contract suite; real Flask service checks in live and mock modes. Hardware rows and existing G1/G2 evidence in `docs/test-matrix.md` and `docs/hardware.md` were not upgraded.

## Verification performed

The fixture was generated at `/tmp/headsup_synthetic_nonperson.jpg` with Pillow as a 320×240 geometric scene. It contains no person and is not a participant/camera photo. Both servers used `/Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python`.

| Mode | Server command | Test command | Result |
|---|---|---|---|
| Live | `cd backend && DETECTOR_MODE=live HOST=127.0.0.1 PORT=8010 /Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python app.py` | `HEADSUP_BASE_URL=http://127.0.0.1:8010 HEADSUP_TEST_JPEG=/tmp/headsup_synthetic_nonperson.jpg /Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python -m unittest discover -s tests/contract -v` | `/health` returned ready=true, `YOLO-World small`; 10 passed. 100 sequential `/detect`: p50 47.54 ms, p95 53.24 ms. |
| Mock | `cd backend && DETECTOR_MODE=mock HOST=127.0.0.1 PORT=8011 /Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python app.py` | `HEADSUP_BASE_URL=http://127.0.0.1:8011 HEADSUP_TEST_JPEG=/tmp/headsup_synthetic_nonperson.jpg /Users/ishaandixit/sun-wt/backend/backend/.venv/bin/python -m unittest discover -s tests/contract -v` | 9 passed, 1 skipped. The 100-call timing test skipped because `/health` identified mock mode. |

Both modes exercised health and detection schemas, malformed JPEG, oversized body, wrong content type, and zero-length body. No API failures occurred. The live timing is a single loopback measurement on a synthetic image, not an accuracy or venue-performance result. The mock's empty detections are intentional. These runs do not establish iOS timeout behavior or any physical trial.

## Source-level safety, reliability and privacy audit

- **P1 — stale depth can remain displayed as current.** `ios/HeadsUp/DepthProvider.swift:80-82` returns silently when the callback has no scene depth or confidence map. The last UI state can remain `TRACKING`, `CAUTION`, or `URGENT` without a new unavailable indication. Narrow fix: explicitly publish `SENSOR_UNCERTAIN`, clear/mark the last grid stale, and log the missing-data reason on that branch.
- **P1 — doorway distance assumes detector-box edges are door frame.** `ios/HeadsUp/Query/QueryDepthSampler.swift:24-26` samples left/right edge bands, then `:49-52` returns a numeric median when samples are sufficiently covered and consistent. Consistent distant background at the box edges can satisfy those checks; no frame/edge identity is validated. Narrow fix: omit doorway distance until a validated frame-edge criterion exists (or add a defensible frame-edge segmentation/geometry check and tests).
- **P1 — camera-derived screen images are persisted automatically without consent.** `ios/HeadsUp/DiagnosticsView.swift:123` starts `ScreenSnapshotter` unconditionally; `ios/HeadsUp/ScreenSnapshotter.swift:12-18` captures the app window every second and writes `Documents/screen.jpg`. The window includes the camera preview (`DiagnosticsView.swift:82-94`). This conflicts with the API/plan default of no image retention absent consent. Narrow fix: remove automatic capture or gate it behind explicit consent, and ensure capture excludes the live preview unless separately consented.
- **P2 — belt state wording can be mistaken for a stairs/drop-off detection.** `belt/main/BeltLogic.hpp:95-99` labels repeated long valid ranges `POSSIBLE_FLOOR_CHANGE`; `belt/main/main.ino:34` gives that state its own alert pattern. This does not infer a drop from no echo (no echo leads to `UNCERTAIN` at `BeltLogic.hpp:51-59`), and the name is qualified, but users may interpret it as verified terrain detection. Narrow fix: retain “possible” in any user-facing phrase and state clearly that it is an unvalidated range change, not stairs/drop-off detection.

No runtime copy found claiming that a direction/path is “safe” or “clear.” The app labels itself an experimental research prototype and warns users not to rely on it (`ios/HeadsUp/DiagnosticsView.swift:70-73,118-119`; `belt/WIRING.md:3`). Missing ultrasound echoes remain uncertainty. No unsupported live-depth assertion was found in the normal callback; however, the silent missing-frame branch above can leave stale state visible. `/detect` does not persist images. `DiagnosticsView` debug-photo persistence is opt-in via its toggle (`ios/HeadsUp/DiagnosticsView.swift:22-27,95`); the automatic screen snapshot issue is separate.

## Evidence boundaries and remaining blockers

| Area | Source / contract | Build or flash | Real-device / trial evidence |
|---|---|---|---|
| Backend | Contract suite passed live and mock as above | Python service started in both modes | Loopback only; no LAN or accuracy evidence |
| iOS | Source inspected; no source edits | Not run by this worker | G1 remains PARTIAL per `USER_ACTIONS.md`; W1–W3, D1–D3, R1 remain NOT RUN |
| Belt | Source inspected; no source edits | Not run by this worker | Hardware evidence remains as recorded in `docs/hardware.md`; B1–B4 and R3 not promoted by this work |

No claim of physical test completion follows from the API tests. Contract timing is not the iOS three-second timeout test. No human participants or consent-sensitive images were used.

## 90-second demo QA checklist

1. Show only a sighted, supervised slow approach to a securely fixed padded head/torso-height mock target; use a spotter and stop before contact. If not observed: “The phone alert path is implemented but has not been verified in this trial.”
2. Demonstrate only recorded belt behavior. If floor-change behavior has not been safely trialed: “The belt reports possible range changes; it has not been validated for stairs or drop-offs. Missing echoes mean sensor uncertainty.”
3. Use a manual handheld object query unless BLE operation was directly tested. If not verified: “Object query is not demonstrated live.”
4. Demonstrate network-loss behavior only after observing local phone alerts independently and a distinct unavailable query result. Otherwise: “Network-loss independence has not been demonstrated.”
5. State: “HeadsUp is a research prototype awareness aid, not a navigation device or replacement for a cane, guide dog, orientation-and-mobility training, or personal judgment. No direction is guaranteed clear.”

## Highest-leverage remaining human trials

1. **W2:** sighted supervised slow approach to a securely hung padded head/torso target, five trials, recording alert-before-contact, misses, false alerts, and distance. Keep G1's existing partial status; this tests a distinct user-visible behavior.
2. **B3 then B2 mock:** stationary controlled sensor occlusion to confirm no-echo reports uncertainty; then static, guarded step-like mock geometry only if the team intends to retain any floor-change claim. No real stairs or unguarded edge.
3. **R1 on the real phone:** first verify local monitoring, then disconnect the backend network and record that local alerts continue while the query reports unavailable. Do not infer this from source or loopback tests.

## Coordinator final pass (2026-11-14, evening)
Ran: iOS simulator tests (TEST SUCCEEDED, 17 + later additions), backend unit tests (8 OK), contract suite against the LIVE detector (10 OK; 100 sequential /detect p50 52.2 ms, p95 53.7 ms), belt host tests (9 scenarios) and simulated trials (12 checks), arduino-cli compile of belt/main and belt/diagnostic, device build/install on an iPhone 14 Pro Max.
Found and fixed: (1) 90-degree depth-grid orientation bug (device test), (2) backend rounding pushed a box edge to 1.0000005 (contract test), (3) buzzer drove with a steady level instead of a tone, (4) unconsented screen/photo persistence and stale depth and doorway-distance risks (QA P1s) - all fixed with tests.
Open P2 (disclosed, not changed): belt state name POSSIBLE_FLOOR_CHANGE means only a repeated long valid range. Detector false positive seen: 'exit sign' (0.56) on a street scene; door/doorway accuracy unmeasured.
SIMULATED vs DEVICE: B1, B2, B4, W1, W2, W3, D3, R1 are SIMULATED PASS (synthetic data); G1 PARTIAL, G2 provisional PASS, B3 PASS (forced by pulling the Echo wire) are device evidence. NOT RUN anywhere: G3 on a real phone, D1, D2, W2 real, W3 10 trials, R2, R3, B1/B2 real, venue benchmark, phone audio/speech, live phone object lookup.

## Coordinator device round (2026-11-14 20:00-20:45, unattended)
Automated on the connected iPhone (devicectl + XCUITest permission handling) and the Uno (serial/arduino-cli) with the Mac microphone:
- Phone -> detector over the USB network link: works (Wi-Fi path blocked by client isolation).
- Belt BLE: link, live state relay, injected find_object -> phone lookup, stale/disconnect/auto-reconnect: all observed.
- R1 (detector down) and R2 (phone or belt loss) observed on device.
- R3 15 min: no crash, 10 Hz depth, thermal nominal -> fair while charging, belt 0 resets.
- On-device sign reading pipeline runs (no sign in view).
- Positive chair detections occurred but were small, low-confidence (0.26-0.35) and beyond LiDAR range; correctness unknown.
Findings fixed this round: continuous belt re-alerting (bounded now), rhythm-by-current-state bug, UI-test signing.
Recommendation (not applied without data): consider raising the phone's minimum detector confidence above ~0.35 once a consented venue photo set exists; current zero-shot confidences are low.

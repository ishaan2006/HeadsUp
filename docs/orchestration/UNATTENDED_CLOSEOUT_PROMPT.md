# HeadsUp v2: unattended closeout directive

Paste this whole file into a coding agent whose working directory is `/Users/ishaandixit/sun` (branch `main`). You are working alone and nobody is available to help. Ishaan is not at the keyboard, the iPhone is unplugged, and no person can walk, press a button, take a photo or click a dialog for you.

## 1. Mission

Every item in `docs/test-matrix.md` and `docs/orchestration/USER_ACTIONS.md` that is NOT RUN, PARTIAL or "needs people/physical setup" must end this run in one of two states:

1. Closed with the strongest substitute evidence that needs no human: simulation, synthetic data, public-domain images, software-injected input on real hardware, or a calculated estimate.
2. Reduced to a single zero-thought action for later (for example "plug in the phone and unlock it"), with automation already waiting to do everything else.

Do not stop to ask questions. Make the most reasonable choice, record it in `docs/orchestration/DECISIONS.md`, and continue. If something is blocked, write BLOCKED with the exact error and move to the next package. Never wait more than 60 seconds on a GUI or permission prompt.

## 2. Ground rules

**Evidence labels.** This project is an awareness aid for blind and low-vision people, and the matrix is what judges and future users will trust, so a simulated result must never read as a physical one. Simulation and generated data are fully allowed; mislabelling them is not. Use exactly these labels in the Status column:

| Label | Meaning |
|---|---|
| `SIMULATED PASS` / `SIMULATED FAIL` | Synthetic input through the real logic. State the model and the seed. |
| `PUBLIC-DATA PASS` / `PUBLIC-DATA FAIL` | Real public-domain photos, not venue photos, through the live detector or Vision. |
| `DEVICE-INJECTED PASS` / `FAIL` | Real hardware ran it, but the stimulus was injected by software (serial command, launch argument), not by a hand or a body. |
| `DEVICE-REPLAY PASS` / `FAIL` | Previously recorded real device logs replayed through the current logic. |
| `ESTIMATE` | Calculated from datasheets or measured figures. Not a test. |
| `BLOCKED` | Attempted, could not run. Give the error. |

Keep the existing device evidence and its wording. Add the new result beside it in the same row (for example `SIMULATED PASS (5/5, seed 1-5); physical trial NOT RUN`). Never write a bare PASS, never write "device" for something no hardware did, never invent timestamps, counts, participants or observations. Every number in the docs must come from a file under `artifacts/` and be reproducible with a command that you also record. A FAIL that is honestly reported is a successful outcome for this run; do not tune thresholds or scenarios until something passes.

**Reproducibility.** Fixed seeds, generators committed, raw per-trial CSV or JSONL saved. No hand-typed results.

**Safety scope.** Nothing in this run widens the product claims. Do not change alert thresholds or the detector confidence floor unless held-out data supports it and you log the decision.

**Git.** Work on `main`. One commit per work package, each leaving the checks green. Author must be `Ishaan Dixit <62216777+ishaan2006@users.noreply.github.com>`. No `Co-Authored-By`, no "Generated with" lines, no session links. Do not push, force, rebase or rewrite history. Do not delete anything under `docs/archive/`. Your first commit adds this file.

**Running services.** A live detector is already running on `127.0.0.1:8000`. Use ports 8010 and above for tests. Only replace the 8000 process in package F, and leave a live detector running on 8000 when you finish.

**Hardware.** Flash the Uno only after the sketch compiles and its host tests pass. After flashing, confirm serial output and the ready state. If a flash misbehaves, reflash the last committed `belt/main_ble`. The belt must end this run flashed, working and advertising, because the demo depends on it.

## 3. Orientation (do this first, about 10 minutes)

Read `README.md`, `docs/test-matrix.md`, `docs/orchestration/STATUS.md`, `USER_ACTIONS.md`, `QA_REPORT.md`, `docs/simulation.md`, `docs/demo.md`, `docs/api.md`. Then establish a baseline and save the output to `artifacts/checks/baseline.txt`:

```sh
cd backend && .venv/bin/python -m unittest discover -s tests && cd ..
clang++ -std=c++17 -Wall -Wextra -Werror belt/tests/belt_logic_test.cpp -o /tmp/belt_test && /tmp/belt_test
clang++ -std=c++17 -Wall -Wextra -Werror belt/tests/belt_sim_trials.cpp -o /tmp/belt_sim && /tmp/belt_sim
xcodebuild -project ios/HeadsUp.xcodeproj -scheme HeadsUp -destination 'platform=iOS Simulator,name=iPhone 17 Pro' CODE_SIGNING_ALLOWED=NO test
arduino-cli board list          # is the Uno R4 WiFi attached? note the port
xcrun devicectl list devices    # expected: iPhone unavailable
```

Known facts so you do not rediscover them: bundle id `org.headsup.prototype`, development team `W7V97JSAHQ`, Python env at `backend/.venv`, launch arguments `-simulateSensors YES`, `-autoQuery <label>`, `-autoQueryDelay/Repeat/Interval`, `-backendURL <url>`, `-autoReadSign YES`. The belt accepts serial `q` (inject find_object) and `s` (BLE status). `belt/tools/ble_probe.py` makes the Mac a BLE central (needs `bleak`). The existing simulated lookup returned `no_confident_detection` because the drawn chair is too abstract for YOLO-World; package D fixes that.

## 4. Work packages, in priority order

Update the matrix and STATUS at the end of each package, so a partial run still leaves the repo coherent.

### A. Remove the two skipped contract checks
The contract suite skips two checks when `HEADSUP_TEST_JPEG` is unset.
- Add `tools/make_fixture.py` (deterministic Pillow scene, no people, no camera photo) and commit its output as `samples/fixtures/synthetic_nonperson.jpg`.
- Make the contract suite default to that file when the variable is unset.
- Done when: contract suite against a live detector on port 8010 reports 0 skipped; against mock it reports only the timing test skipped.

### B. One command for every check
Add `tools/check_all.sh`: starts a live detector on a free port, runs backend unit tests, contract suite (live and mock), belt host tests and simulated trials, iOS simulator tests, then stops what it started. Writes `artifacts/checks/<timestamp>.txt` and exits nonzero on any failure or unexpected skip. Use it as the gate before every commit.

### C. Public-image benchmark (D1, detector confidence, sign reading)
Replaces "10 consented door photos" with real photos that need no consent.
- Download from Wikimedia Commons through its API. Accept only CC0 or public-domain files. Reject any image with a person, face or licence plate: check each one yourself by viewing it and also by running the detector's `person` class. Resize to at most 1280 px on the long side.
- Target set under `samples/public/`: 10 door/doorway images in split `heldout`, 10 more in split `train`, 6 chairs or tables, 5 signs with clear text (EXIT, room numbers), 4 negatives with no door (walls, corridors, landscapes). Varied angles, lighting and door types.
- `samples/public/manifest.csv` with columns `image,split,expected_labels`, and `samples/public/SOURCES.csv` with file, source URL, author, licence, retrieval date.
- Before running anything, write the scoring rule into `samples/public/README.md` (for example: a door image is a hit if `door` or `doorway` is predicted; any other class is a false positive). Do not change the rule after seeing results.
- Extend `backend/tools/benchmark.py`: keep per-detection confidence, print a summary (hits out of N, false positives, latency p50/p95), and add a threshold sweep that uses the `train` split only.
- Record D1 as `PUBLIC-DATA PASS` or `PUBLIC-DATA FAIL` with the real count out of 10 on `heldout`. If it is below 8/10, say so and soften the door wording in `docs/demo.md`. Apply a new minimum confidence only if the sweep on `train` improves `heldout`; log it in DECISIONS either way.
- Run the 5 sign photos through `SignReader` in a simulator test and add row `OCR-PUBLIC`.
- If there is no network, generate rendered door scenes instead, label the row `SIMULATED`, and say why.

### D. Virtual trials for the phone (W1, W2, W3, D2, D3)
Replaces walking and padded-obstacle trials. `ios/HeadsUp/HazardLogic.swift` only imports Foundation, so it can be compiled on the host with `swiftc` or driven from XCTest.

1. **Monte Carlo harness** (`tools/sim/` or a test target) that drives the real `HazardLogic` and the real raw-sensor to portrait mapping, writing per-trial CSV to `artifacts/simulated/<trial>/`:
   - W2: 5 headline trials plus a 200-run sweep. Vary approach speed 0.3 to 1.5 m/s, start distance 3 to 4 m, obstacle size, depth noise 1 to 3 cm, confidence dropouts 0 to 20 percent, frame-interval jitter around 10 Hz. Report the alert-before-contact rate, distance at CAUTION and URGENT, and warning lead time. Report the conditions where it fails.
   - W1: false-alert count over 5 simulated minutes each for a stationary wall at 0.5, 1 and 2 m, and for an object passing sideways without approaching.
   - W3: 10 trials per column (left, center, right) with randomised patch position and size. Report correct side out of 10.
2. **Ground-truth lookup scenarios in the simulator** (D2, D3). Add `-simScenario <name>` and `-simFixtureDir <absolute path>` to the simulated sensor source. A scenario is a JSON file plus an image: paste a public-domain chair or table photo from package C onto the frame at a known pixel position, write a matching depth patch at a known distance, and store the true bearing (from the fixture intrinsics) and distance. Simulator apps can read host paths, so load from the repo; never bundle these photos into the device build. Run 5 scenarios against the LIVE detector and compare the spoken result with ground truth: direction correct out of 5, distance within 0.5 m out of 5, distances omitted. Add one doorway scenario with a far background and confirm the distance is omitted.
3. **Replay, if logs exist.** Search the Mac for earlier real-device logs (`headsup-20261114-*.jsonl` outside the repo, for example in scratch or temp folders). If found, copy them to `artifacts/device/2026-11-14/` (they are numbers only) and replay the recorded 3x3 grids through the current `HazardLogic`. Report whether the recorded states are reproduced as `DEVICE-REPLAY`. If none are found, skip silently.

Every log from this package must keep `"mode":"simulated"`.

### E. Belt (B1, B2, B4, BLE-2, R3)
1. **Walking model on the host** in `belt/tests/belt_walk_sim.cpp`, through the real `BeltLogic`. Geometry from the G2 row: sensor about 70 cm above the floor, beam about 31 degrees below horizontal (136.5 cm slant range). Add gait pitch oscillation of 3 to 6 degrees at 1.6 to 2 Hz, vertical bob of 2 to 4 cm, surface noise, and dropout rates of 2, 5, 10 and 20 percent including bursts. Five seeded 60 s trials per condition.
   - B1: count false floor-change and near-object events.
   - B2: step-down ledges of 10, 15, 20 and 30 cm entering the beam, with the range computed from the geometry. Report detections out of 5 per height. It is expected that small steps do not reach the 1.45x threshold; report that plainly, because it is the evidence behind "drop-off detection is not claimed".
2. **Injected presses on the real board**, only if the Uno is attached. Add serial test commands to `belt/main_ble` that feed synthetic button edges into the same `ButtonLogic` and `DoublePressLogic` instances the pin uses: `d` double press, `h` 3.3 s hold, `m` short press. Cover them with host tests first, then compile and flash. With the Mac as BLE central (`belt/tools/ble_probe.py`; install `bleak` into the venv) and the serial log, run each command 5 times and record whether the button notification, recalibration and mute toggle occur. Rows BLE-2 and B4 become `DEVICE-INJECTED`, with "physical press NOT RUN" kept in the notes. If macOS shows a Bluetooth permission prompt you cannot answer, record BLOCKED and rely on the serial log alone.
3. **Endurance.** A 60 minute run on USB power with the Mac as BLE central: resets, link uptime, longest heartbeat gap. Add it to R3 as belt-only evidence. Run it in the background while you do other packages.
4. **Battery.** Add an `ESTIMATE` of belt runtime on the power bank from datasheet currents, and check whether a power bank's low-current auto-off could cut power to a board drawing this little. The battery run itself stays NOT RUN.

If the Uno is not attached, do item 1 only and mark items 2 and 3 BLOCKED.

### F. Networking that needs no manual re-entry
Problem: the Mac's USB-link address changes every time the phone is plugged in, the app stores a fixed URL, and the detector currently listens on loopback only.
- `backend/run_live.sh`: start the live detector reachable from the phone without exposing it to the venue. Preferred design: listen on all interfaces but reject any client outside loopback, link-local `169.254.0.0/16` and the iPhone hotspot subnet (verify the range; it is normally `172.20.10.0/28`), extendable with `HEADSUP_ALLOW_CIDRS`. Rejected clients get 403. Add unit tests. Allowed clients must see no change to the frozen contract in `docs/api.md`. If you choose a different design, log why.
- Advertise the service on the local network as `_headsup._tcp` (the built-in `dns-sd -R` is enough, no new dependency).
- iOS: when the saved backend URL fails its health check, discover `_headsup._tcp` with `NWBrowser`, resolve it and use it for that session. Add `NSBonjourServices` to `ios/Info.plist`. Keep the manual URL field and `-backendURL` override working. Unit test the selection logic and prove discovery once in the simulator against the running detector.
- `tools/net_preflight.sh`: prints every candidate URL and curls `/health` on each.
- Device verification of this package is not possible now. Mark it "built, simulator verified, device pending" and let package G verify it.

### G. Phone-return watcher
The one human action left for the phone should be "plug it in and unlock it".
- `tools/phone_return.sh`: poll `xcrun devicectl list devices` every 10 s. When the iPhone is connected: make sure `backend/run_live.sh` is up, find the Mac address on the USB link, build and install the current app (`-allowProvisioningUpdates DEVELOPMENT_TEAM=W7V97JSAHQ`), run `HeadsUpUITests/DeviceTrialUITests/testDeviceTrial` with `TEST_RUNNER_HEADSUP_BACKEND_URL` set, copy the SessionLog JSONL files out of the app container, summarise them with a small analysis script, and write everything to `artifacts/device/<timestamp>/RESULTS.md`. If the phone is locked, post a macOS notification asking for it to be unlocked and keep retrying.
- It must not edit the matrix or commit. A later reviewer promotes its results.
- Give it a `--dry-run` mode that performs the same steps against the simulator, and run that once to prove the path.
- Start it in the background with `nohup`, write a pid file and log under `artifacts/device/`, confirm it survives your shell exiting, and document the stop command in STATUS. Do not install LaunchAgents or anything else outside the repo.

### H. Demo fallback recording
Record the simulator running the approach scenario, one successful ground-truth lookup and the detector-down case with `xcrun simctl io <udid> recordVideo`, with the SIMULATED SENSORS banner visible throughout. Save `artifacts/simulated/demo.mp4` (keep it small; gitignore it if it exceeds 20 MB and say where it is). Reference it in the "If it fails" column of `docs/demo.md`, keeping that file's rule that a recording is always announced as "recorded, not live".

### I. Closeout
- `docs/test-matrix.md`: every row updated with the new label, counts, seed, evidence path and reproduce command. Add a short legend for the labels in section 2.
- `README.md` "What is and is not verified": rewrite from the matrix, in three groups: physically verified, verified by simulation or public data, still not run.
- `docs/orchestration/USER_ACTIONS.md`: replace the remaining-actions list with the shortest honest list of what still needs a person, each with its one action (expected: plug in and unlock the phone; optional physical trials).
- `docs/orchestration/STATUS.md` and a new dated section in `QA_REPORT.md`.
- Audit before you finish: from a fresh shell, rerun every reproduce command you recorded and confirm each number in the docs matches the file in `artifacts/`. If your harness can start a separate reviewer with no context, have it check claims against evidence and fix what it finds.
- `tools/check_all.sh` green, `git status` clean, tag `closeout-<today's date>`.

## 5. Final report

End with one table: matrix row, status before, status after, evidence path, reproduce command. Then list anything BLOCKED with its error, the watcher's pid and stop command, what is running on port 8000, the state of the belt firmware, and the remaining human actions in order of value. Keep it factual and short.

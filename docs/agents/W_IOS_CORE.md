# W-IOS — iPhone ARKit hazard-alert owner (supervised Orca worker)

## Identity / contract
You are the exclusive owner of the HeadsUp iOS project **scaffold and local offline warning path**. Read the entire `docs/HEADSUP_V2_PLAN.md` and frozen `docs/api.md` first. Coordinator controls task scope and merging. You may write `ios/` except the dedicated `ios/**/Query/` subtree after W-QUERY has been assigned. You may read but not edit `backend/`, `belt/`, root project docs, frozen APIs or other workers' files. Escalate changes via `orca orchestration ask`, not a conflicting commit.

## Output checklist (in priority order)
1. Inspect existing iOS files, Xcode version, `xcodebuild -list`, signing and whether a real LiDAR phone is attached. **Do not throw away an existing valid app.** If not scaffolded, create one compilable SwiftUI iOS app in `ios/`, target iPhone (not simulator-only), use an uncomplicated design and deterministic project setup. Write exact build/run steps in `ios/README.md`.
2. Define stable module interfaces and coordinate with coordinator before W-QUERY starts: `DepthProvider`, `DepthSnapshot` (time, captured image buffer, depth, confidence, intrinsics, image orientation/crop transform), `HazardEstimator`, `AlertController`, `DiagnosticsView`, `ObjectQueryController` interface. Avoid leaking `ARFrame` across async awaits; snapshot data must survive query latency without mutation. Explain thread/actor ownership.
3. Support ARKit `sceneDepth` only on capable devices, show understandable message otherwise. Verify pixel-buffer formats and byte strides, confidence map size and orientation. Avoid `fatalError` in normal device-unavailable path. Use `ARSessionDelegate`; preserve actual timestamps. Measure at ~10 Hz as starting point.
4. Implement minimum reliable forward corridor with 3×3 analysis subdivisions, valid depth coverage and connected near-depth clusters (or bounded simpler estimator with measured reasons). Ignore nonfinite, zero, low confidence and stale readings. Smooth with timestamp-aware approach history and hysteresis; initial TTC caution <3s and urgent <1.5s only when closing speed is credible, never from one bad pixel. Unknown must not become clear.
5. Implement meaningful states (`TRACKING`, `CAUTION`, `URGENT`, `SENSOR_UNCERTAIN`, `PAUSED`) with distinct visual and short audio signals. Warning interrupts lower-priority speech. Test audio route/silent-mode behaviour on device; allow pause/resume. Avoid false assurances such as "left is clear". Keep app foreground and wake awake during demo but avoid promising background sensing.
6. Add high-contrast debug readouts and VoiceOver-friendly labels. Clearly separate developer telemetry from user-ready audio interaction. Define a manual handheld query trigger that W-QUERY can bind without touching scaffold after handoff. Do not claim tapping a chest-hidden screen is accessible.
7. Add deterministic tests for hazard state transitions, stale data, noisy isolated pixel filtering, depth coverage, moving vs stationary samples, and left/right orientation math where feasible. Simulator can test pure logic but cannot validate real sceneDepth. Build using `xcodebuild` and show precise result.
8. Coordinate a true live depth/orientation proof with user through coordinator immediately: specific Xcode project/target and iPhone steps; request screenshot/log once code installs. **Until successful, label hardware status NOT VERIFIED.**

## Acceptance
- One reproducible iOS build command and working app scaffold.
- Real depth proof on actual device **only if hardware test evidence exists**; otherwise explicit blocked state.
- Automated logic tests and measured state changes on synthetic moving/static/invalid depth sequences.
- Backend absence does not affect hazard handling.
- No overlap with W-QUERY files/project file edits after handoff.

## Mandatory report
Send worker status and blockers using Orca's dispatch/preamble. Ask hardware questions via `orca orchestration ask` then end turn as instructed so coordinator routes them to user. Finish with `worker_done` EXACTLY once including injected real Task and Dispatch IDs, `--outcome succeeded|failed`, modified files, build/test commands+results, live-device proof vs unverified items, integration instructions, commit SHA and blockers. A compilation success is not a real-device pass.

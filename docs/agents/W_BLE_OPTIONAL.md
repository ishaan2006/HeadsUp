# W-BLE — optional BLE belt button -> iPhone query (ONLY AFTER MVP VERIFIED)

**Do not launch unless the coordinator has approved the single stretch goal and recorded the known-good MVP commit.** Read `docs/HEADSUP_V2_PLAN.md` section 7. You must coordinate exact allowed files; avoid concurrently editing belt/ios files controlled by another still-running agent. Ownership plan must be explicit, or return blocked.

## Timeboxed spike
1. Read installed ArduinoBLE version and Arduino Uno R4 WiFi compatibility; confirm board supports the needed BLE peripheral role. BLE uses no Uno Wi-Fi. Add stable custom UUIDs to a shared `docs/ble.md` ONLY with coordinator approval; start with one `button_event` notify byte and one `status` notify byte, not an elaborate protocol. Define sequence counter or edge semantics to avoid duplicate triggers.
2. Uno runs as peripheral: short press remains mute, long hold remains recalibration, **double press** sends `find_object` only after debounce/window; local sensor reading/buzzer never depend on connection or blocking BLE call. Device continues autonomous warning when phone disconnected.
3. iOS uses `CoreBluetooth` central: permissions, discovering by stable service ID, state `linked/connecting/stale`, bounded reconnect, subscribe to event, trigger same frozen query pipeline as handheld. Never claim an unknown or stale belt state as 'safe'. App stays foreground for demo.
4. Test actual phone+board: connect, double-press one query, disconnect and verify local Uno alerts persist, reconnect and ensure no phantom query. Timebox 45 minutes of practical integration; if connection or event cannot be reliably shown, halt and revert optional branch **without touching the known-good MVP**.
5. Report actual steps, time, BLE firmware/phone build status, observed packet events and failure cases. Do not claim hands-free lookup unless it works end-to-end mounted.

Communicate with coordinator using `orca orchestration ask`; complete exactly once using `worker_done`, real injected IDs, outcome, code/tests/evidence and rollback recommendation.

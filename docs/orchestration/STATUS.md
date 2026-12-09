# STATUS (coordinator-owned) - 2026-11-14 ~20:30
Stages: CODE WRITTEN -> UNIT TESTED -> BUILT/FLASHED -> REAL DEVICE VERIFIED. Each stage is separate. The test matrix is authoritative.

| Unit | Code | Unit tested | Built/Flashed | Real device |
|---|---|---|---|---|
| iOS app: depth grid, hazard states | yes | yes | installed on iPhone 14 Pro Max | Live depth + left/center/right mapping (PARTIAL); depth keeps running when the detector is down (R1) |
| iOS object lookup | yes | yes | yes | Real frames -> detector over USB link, 6/6+ HTTP 200, 88-233 ms; only "no confident detection" seen (phone faced a ceiling) |
| iOS sign reading (Vision) | yes | yes (4 sim tests) | yes | Runs on device 54-210 ms; no sign in view |
| iOS BLE bridge | yes | yes (parser) | yes | Links to belt, receives states + find_object, marks stale, auto-reconnects |
| Backend (YOLO-World) | yes | 8 unit + 10 contract | runs on Mac | Serves the phone; venue accuracy NOT RUN |
| Belt main (no BLE) | yes | 9 + 15 sim checks | flashed earlier | Sensor, near-object, no-echo->UNCERTAIN, mute, rhythms by microphone |
| Belt main_ble | yes | 5 host scenarios | flashed now | Advertises, links, relays state, injected find_object reaches phone; survives app loss (R2) |

Running now: R3 15-minute endurance (phone + BLE belt + lookups every 60 s), USB power, not battery.
NOT RUN (needs people/physical setup): walking trials, padded obstacle approach, real double press, door benchmark, battery-only run, Wi-Fi without client isolation.

## Left running at handoff (2026-11-14 ~20:50)
- iPhone: app `org.headsup.prototype` open; saved backend URL http://169.254.127.13:8000 (USB link).
- Mac: live detector running on 127.0.0.1:8000 (the phone was unplugged at ~20:55, so the USB link is gone). Python env now lives in `backend/.venv` (rebuilt after worktree cleanup). When the phone is plugged in again, find the Mac's USB-link address with `ifconfig | grep 169.254` and restart: `cd backend && HOST=<that address> DETECTOR_MODE=live .venv/bin/python app.py`; the app's saved backend URL is http://169.254.127.13:8000, so update it in the app if the address changes.
- Uno: `belt/main_ble` flashed (BLE + all main behaviour). Reflash `belt/main` for the non-BLE known-good build.
- Tags: prototype-2026-11-14, device-trials-2026-11-14.

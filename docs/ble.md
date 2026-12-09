# Optional belt BLE query trigger

This is an optional foreground iPhone central and Uno R4 WiFi peripheral. The belt's sensing and buzzer path runs locally; BLE calls occur in the loop through `BLE.poll()` and never decide whether an alert sounds. The double-press classifier delays a single short press until its 600 ms window expires, preventing a recognized double from also toggling mute.

## GATT contract

All UUIDs are stable custom UUIDs in the `8b3f0000-6d2a-4c9e-9f31-6a8d2b7c4100` family.

| Attribute | UUID suffix | Properties | Payload |
|---|---|---|---|
| Service | `0001` | — | HeadsUp belt service |
| State | `0002` | read, notify | One byte: `0 ready`, `1 near`, `2 floor_change`, `3 uncertain`, `4 muted` |
| Button | `0003` | notify | One byte: `1 find_object` |
| Heartbeat | `0004` | read, notify | Four byte unsigned `millis()` value, little-endian, emitted once per second |

State updates on change; heartbeat updates once per second. A link age above three seconds is `belt link lost`; it never means that the belt sensor has a favorable reading. The BLE bridge callback only signals an event; the application owner must connect it to the existing explicit query pipeline.

At 115200 baud, serial `q` emits the same `find_object` notification and prints `INJECTED_FIND_OBJECT`; `s` prints `BLE_CONNECTED,<central addr>` or `BLE_ADVERTISING`. `q` is a **SIMULATED injected event**, not a human button press, and it cannot establish that a double press works in practice. The sketch logs BLE connects and disconnects to serial. The phone writes `ble_connected`, `ble_disconnected`, `ble_state(value)`, `ble_find_object`, and `ble_stale` records to its existing numbers-and-labels session log.

## Spike cut criterion

Timebox practical integration to **45 minutes**. If a working phone-to-board connection and button event are not observed within that spike, remove this optional branch and retain manual handheld query. A code compile is not a successful connection or event demonstration.

## Verification limits

The pure press logic, parser, host compilation, Arduino compilation, and Swift compile checks can be verified in software. No real BLE connection or packet event has been tested; the bridge has not been exercised with an iPhone and board. No real-device verification is claimed. Host and simulator fixtures are **SIMULATED**. The bridge is compile-checked only because CoreBluetooth hardware is unavailable in the simulator.

# Hardware verification (from user photos, 2026-11-14)

| Item | Evidence | Status |
|---|---|---|
| Board | Rear label "UNO R4 WiFi" (photo) | VERIFIED by photo |
| Grove Base Shield | Stacked on Uno; port silkscreen D4 (D5/D4), D3, D2 (D3/D2): signal is last pin of port | VERIFIED by photo |
| 5V/3.3V slider | Knob appears toward the 5V end in a side photo; not conclusive | UNVERIFIED — user asked to slide fully to 5V |
| HC-SR04 labels | Back view: Gnd, Echo, Trig, Vcc (left to right); front view consistent | VERIFIED by photo |
| Grove Buzzer v1.2 | Pins GND, VCC, NC, SIG | VERIFIED by photo; beep behaviour NOT tested |
| Grove Button v1.1 | Pins GND, VCC, NC, SIG | VERIFIED by photo; press polarity NOT tested |
| Wiring | User reports Vcc on 5V and other jumpers/ports correct; photos consistent, sockets not independently verified | USER-REPORTED |
| Power-up, echo readings | none yet | NOT RUN |

Pin contract: HC-SR04 VCC->5V, GND->GND, TRIG->D9, ECHO->D10; buzzer SIG->D4 port; button SIG->D2 port. See belt/WIRING.md. Photos contain bystanders and are NOT committed.

## Real-device observations (2026-11-14, coordinator-flashed diagnostic via arduino-cli)
- Sensor: 12 s stationary capture, unspecified angle (slightly tilted): 161/161 VALID, median 132.5 cm, range 132.4-132.9 cm. NOT the 60 s / 45-degree floor test (G2 NOT RUN).
- Buzzer: after the 2.7 kHz tone test the user reported hearing it (user-reported). The earlier steady-level test result is not known. main.ino now drives the buzzer with tone(); this build is compiled, not yet flashed or heard.
- Button polarity: NOT RUN.
- Button (real device, 2026-11-14 ~19:05, diagnostic sketch serial): idle level 0, pressed level 1 (HIGH when pressed). 8 press/release pairs recorded (user pressed more than the 3 requested); presses lasted ~100-570 ms; one contact bounce observed (transitions at t=167111, 167113, 167129, 167281 ms) so debounce is needed. Polarity VERIFIED on this unit.
- G2 (real device, 2026-11-14 ~19:15): 62 s stationary capture with sensor taped under a table edge (~70 cm above polished terrazzo floor, angle set by eye, not measured): 826/826 VALID, median 136.5 cm, stdev 0.14 cm. Implied angle ~31 deg below horizontal if the echo is the floor (70/136.5); a different reflector is possible. PASS (provisional) on the 80% valid criterion only.
- Main sketch (real device, 2026-11-14 ~19:35): calibrated baseline 136.6 cm, READY; object at 5.6 cm and 69 cm -> POSSIBLE_NEAR_OBJECT (serial); short button press toggled muted 0->1->0 (serial). User reports hearing beeps during the near-object test (user-reported; chirp count and pattern NOT recorded, so the 3-chirp pattern is unverified). No-echo -> UNCERTAIN (B3) NOT RUN: covering the sensor at ~1 cm returned a valid 5.6 cm echo, not a missing echo.
- Audio evidence via the Mac microphone (2026-11-14 ~20:00; recordings analysed then deleted, only numbers kept): diagnostic 't' produced 2.7 kHz bursts of ~0.3 s at up to ~90x the background 2.7 kHz level (two separate trials); 'b' (steady level) produced a weaker broadband sound. Main sketch 'p' pattern demo: four distinct rhythms recorded in order (READY 2 short, NEAR 3 short, FLOOR 1 long ~0.4 s, UNCERTAIN 2 spaced ~0.3 s), with a few extra short bursts likely from room noise. MEASURED on device; distance to mic and loudness for a wearer not measured.
- Main sketch change after device testing: alerts for a continuing state now sound at most 3 times at 2 s spacing, then every 15 s (the user found the old 2 s repeat "continuous"); rhythm is fixed by the state that started it. Host-tested (6 alerts in a simulated 60 s UNCERTAIN episode) and flashed; the reminder interval has NOT been heard on the device yet.

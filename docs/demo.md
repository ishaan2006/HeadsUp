# 90-second safe demo and recovery path

Rules: sighted wearer and a spotter; padded or cardboard mock hazards only; no stairs, edges, roads or blindfolds. Say plainly that this is a research prototype, not a safety device. Only claim what `docs/test-matrix.md` shows as PASS or PARTIAL, and say which.

| Time | Segment | Do | Say / show | If it fails |
|---|---|---|---|---|
| 0-10 s | Problem | Hold the phone and belt | "A cane finds the ground; upper-body obstacles can be missed. This is a research supplement, not a safety device." | n/a |
| 10-35 s | Phone LiDAR | Slowly walk toward a padded head-height mock obstacle with the app running | Depth grid, state changes (TRACKING -> CAUTION -> URGENT) and tones. Show the measured trial count honestly (W2 is NOT RUN until trials are logged). | Show the debug grid reacting to a hand at 45 cm and say W2 was not completed. Never show a prerecorded run as live. |
| 35-55 s | Belt | Bring a book into the sensor beam; cover the sensor | Near object -> 3 chirps; covered sensor -> distinct fault chirps ("sensor uncertain", not a drop-off). Mention it was measured stationary only. | If no beep: show the serial lines (`state` column) and say the audible pattern was not verified. |
| 55-80 s | Object lookup | Take the phone in hand, pick "chair", tap Find | Short spoken result with direction; distance only if defensible; doorways without distance. Backend must be the LIVE one (health shows a real model name, not MOCK). | If the backend is down it must say "Object lookup unavailable". A clearly labelled recorded result may be shown only with the words "recorded, not live". |
| 80-90 s | Degraded mode | Stop the backend (or Wi-Fi) | Hazard tones and the belt keep working; lookup reports unavailable (R1). | Say R1 not verified if it was not run. |

Pre-flight (5 minutes before): charge phone and power bank; start backend live (`HOST=0.0.0.0 DETECTOR_MODE=live`) and open `/health` in phone Safari; confirm the app backend URL; plug the belt in and wait for the two ready chirps; photograph the wiring.

Answers: "Why not Apple Magnifier?" It already offers detection and warns against navigation use; this explores offline upper-body proximity plus a separate floor sensor, with no claim of better safety. "Does it detect stairs?" No validated claim. "Did blind users validate it?" No, unless they actually participated; blindfolding a sighted person is not validation.

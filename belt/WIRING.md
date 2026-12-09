# HeadsUp belt prototype wiring and measurement worksheet

This is a prototype awareness aid. It does not establish that a route or direction is safe, and it must not replace a white cane, guide dog, mobility training, or personal judgment. Do not test near stairs, roads, or traffic, and do not use a blindfolded wearer.

## Pin map (verify module and shield markings before powering)

| Module signal | Uno R4 WiFi / Grove shield |
| --- | --- |
| HC-SR04-like VCC | 5V |
| HC-SR04-like GND | GND |
| HC-SR04-like TRIG | D9 |
| HC-SR04-like ECHO | D10 |
| Grove buzzer SIG | D4 |
| Grove button SIG | D2 |

Disconnect USB and the power bank before wiring. Read the sensor's printed VCC/TRIG/ECHO/GND labels; do not infer pin order from its position. Confirm the Grove shield voltage selector is at 5V. Grove D4 and D2 ports expose adjacent pins: use the connector's SIG pin, not an adjacent power pin. Module signal behavior, buzzer polarity/type, and button press polarity remain unverified until observed on this exact hardware.

## Diagnostic

Open diagnostic/diagnostic.ino, select **Arduino UNO R4 WiFi**, select the connected board port, upload, then open Serial Monitor at **115200 baud**. The CSV header is t_ms,echo_us,range_cm,status; button changes are reported as BUTTON_LEVEL records. Send b in the monitor to request one short buzzer test. Confirm the button's released and pressed values and buzzer response by observation. Keep the sensor pointed at a static, nonhazardous target.

## Main sketch

Open main/main.ino, select the same board and port, and upload. Serial CSV is t_ms,raw_cm,baseline_cm,valid_pct,state,button,muted. Hold the button for at least 3 seconds to restart baseline calibration on a known stationary surface; a shorter press toggles the mute overlay. Baseline and threshold values are engineering starting values and require measurement.

## Static floor measurement worksheet

Use a sighted operator and an ordinary flat floor, with the device held securely at a fixed position. No person should walk toward a step or edge. Make a cardboard angle wedge and mark 45° below horizontal first; record readings for 60 seconds, then repeat at 60° only if needed. A workable angle provisionally has at least 80% valid readings, but this is not a validated performance or safety threshold.

| Angle below horizontal | Start time | Duration | Valid samples | Total samples | Valid fraction | Notes |
| --- | --- | --- | ---: | ---: | ---: | --- |
| 45° | | 60 s | | | | |
| 60° if needed | | 60 s | | | | |

If echoes are sparse or unstable, record that and re-scope the prototype to forward low-object sensing. A missing echo is sensor uncertainty, not a verified floor change. Check power-bank operation for 10–15 minutes separately; do not report it as verified until observed.

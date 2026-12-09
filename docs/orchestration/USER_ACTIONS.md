# USER ACTIONS

## H-001 — iPhone ARKit LiDAR proof (G1) — blocking for live depth only
Phone: Ishaan's iPhone (iPhone15,3 = iPhone 14 Pro Max, iOS 26.6.2), currently offline to Xcode. Status: REQUESTED 2026-11-14; READY (project merged to main).

## H-002 — Belt wiring inspection (unpowered) — nonblocking. Status: REQUESTED 2026-11-14.

## H-003 — iPhone Safari -> Mac mock /health (G3) — nonblocking. Status: REQUESTED. Mock server on http://10.157.186.101:8001/health (LAN IP of en0).

H-003 EMULATED 2026-11-14 17:36: iPhone 17 Pro *Simulator* Safari + 5 curl requests from the Mac to http://10.157.186.101:8001/health all returned 200 with the MOCK JSON (server log shows requests from 10.157.186.101). The simulator shares the Mac's network, so this does NOT prove a real iPhone can reach the Mac (macOS firewall is currently disabled). G3 remains NOT RUN until a physical iPhone does it.

H-001 PARTIAL EVIDENCE 2026-11-14 17:46: Coordinator built/signed (personal team, bundle com.ishaandixit.headsup) and launched on iPhone 14 Pro Max via devicectl. Pulled log from device: sceneDepthSupported=true; live 3x3 depth cells (0.58-3.2 m) and confidence at ~10 Hz. Side-orientation test (left/right cover with markers) NOT yet done -> G1 still not PASS.

H-001 RECHECK 2026-11-14 ~18:15 (real iPhone 14 Pro Max, log headsup-20261114-180606+): after portrait fix, hand in LEFT third -> left column near/no-depth in 79% of frames (center 0%, right 0%); hand in RIGHT third -> right column 28% (left 0%, center 0%); CENTER trial weak (center 3%, right 10%) = inconclusive, hand placement likely poor. Left/right orientation: consistent with correct; center NOT demonstrated; only 1 trial each, so G1 = PARTIAL, not PASS. W3 (10 trials) NOT RUN.

H-001 CENTER RETRY 2026-11-14 ~18:20: hand present at t=297-306s under marker 'center' -> middle column near/no-depth in all those frames, left column also (hand wide at ~45 cm), right column never. Left, center, right columns each responded on the real device after the portrait fix. G1 = PARTIAL (1 trial/side, hand not padded object; W3 NOT RUN).

H-004 WIRING 2026-11-14: user states (not photo-confirmed at socket level): red/Vcc on 5V, other sensor jumpers and Grove ports correct. Photos IMG_1205-1207 consistent but socket-level position not independently verified. Wiring = USER-REPORTED.

## Remaining human actions (coordinator stopped asking at user request; everything else was simulated or left NOT RUN)
- [DONE 2026-11-14 19:47: app relaunched normally by the coordinator; copy of Documents showed no screen.jpg or frames/] Open the app once on the phone with the screen unlocked: this deletes leftover debug photos/screen snapshots stored in the app's Documents folder on 2026-11-14 (the new build deletes them on every normal launch).
- H-003/G3: iPhone Safari -> http://<mac-ip>:8000/health x5 (start the backend with HOST=0.0.0.0 first).
- D1/D2: 10 consented door/chair photos for the detector benchmark (backend/tools/benchmark.py); live phone lookup trials.
- W2/W3: padded-obstacle approach trials with a spotter; B1/B2/R3: walking and battery runs.
- BLE trigger and OCR were not built (stretch).

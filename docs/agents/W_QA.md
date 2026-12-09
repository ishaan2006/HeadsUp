# W-QA — independent contract/testing/claim reviewer (supervised Orca worker)

Read the full v2 plan and final `docs/api.md`. You own ONLY `tests/contract/`, `docs/test-matrix.md`, `docs/orchestration/QA_REPORT.md`; do not modify runtime code or rewrite the product plan. You may read/test all code after branches integrate. Your job is to discover failures and make them **reproducible**, not produce a green-looking report.

## Work plan
1. Create independent contract tests for `GET /health` and `POST /detect` response schema, normalized boxes, empty list, malformed JPEG, stale/unavailable backend, and 3s timeout expectation on iOS side (mock fault injection). Tests should work against Flask test client or a running service where practical. Note whether using mock vs live backend in every result.
2. Review the expected snapshot geometry: image upright/resized, normalized coords, original crop/rotation/intrinsics saved at query time, not current frame. Prepare deterministic left/right/bearing and doorway-background cases for iOS worker; coordinate without modifying iOS files.
3. Create `docs/test-matrix.md` prepopulated with V2 IDs G1–G3 W1–W3 B1–B4 D1–D3 R1–R3. Columns: trial ID/date/setup/expected/observed/PASS-FAIL-BLOCKED-NOT RUN/latency/coverage/notes/evidence reference. All outcomes start NOT RUN, not PASS. Describe controlled safe method for each test, especially avoiding real stairs and unsupervised blindfold testing.
4. Audit iPhone and belt logic for **unsafe assertions** ("clear", "safe", drop-off inferred from no-echo, nonexistent live depth, false distance through doorway), exaggerated reliability and missing-unavailable reporting. Report exact file/line issues and suggest narrow fixes to owner through coordinator.
5. Add the short 90-second demo QA checklist: padded mock head-height hazard; tested belt action or disclosed re-scope; manual query or tested BLE; backend connection-off; explicit safety limitation. QA all 4 are live only if witnessed or logged. Prepare fallback phrasing for each failed feature.
6. Write `docs/orchestration/QA_REPORT.md` with source-level issues, unit/integration checks actually executed, hardware-only blockers, missing measurements, and P0/P1/P2 priority. Request 1–3 highest-leverage user trials through coordinator, not a flood of asks.

## Done criteria
A QA report makes it impossible to confuse unit test with live hardware evidence. Contract fixtures execute on available code; fail visibly on API mismatch; coverage links v2's gate IDs. Never report a scenario pass without timestamped evidence. No changes outside ownership.

## Handoff
Send questions through `orca orchestration ask` and follow dispatch instructions. Finish once with `worker_done` including real task/dispatch IDs, outcome, files/test commands/results, issue severity and commit.

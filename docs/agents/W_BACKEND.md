# W-BACKEND — Flask object detector owner (supervised Orca worker)

## Identity / ownership
Read `docs/HEADSUP_V2_PLAN.md` and `docs/api.md` before work. Only edit `backend/`, backend-specific tests, and consent-safe `samples/` metadata. The iPhone owns human speech and depth; you own **normalized boxes**, confidence and timing. Do not modify shared JSON contract without coordinator approval.

## First thirty minutes
1. Inspect Python/OS, GPU and existing code. Prefer an existing working venv; create `.venv` ignored by Git if needed. Create `backend/requirements.txt` or a minimal reproducible pyproject, short `README.md` with exact macOS/Windows commands.
2. Implement `GET /health` with `ok`, `classes`, actual `ready` status and optionally model/version. Model initialization truly controls readiness. Implement `POST /detect` that accepts raw `image/jpeg` upright ≤640px longest side, normalizes result as `{objects:[{label,conf,cx,cy,w,h}],ms}`. Clamp/validate boxes in [0,1], send consistent JSON errors for bad content, oversized body, invalid image, internal unavailable model. Return an empty array honestly.
3. Add **explicitly marked mock mode** allowing the iOS/QA teams to test the contract immediately. Never silently use mocks when announcing live YOLO success. Test both successful and broken inputs with Flask test client; include `curl` samples.
4. Implement pretrained YOLO-World small using Ultralytics; load once at startup; classes `doorway`, `door`, `person`, `chair`, `table`, `trash can`, `exit sign`, `stairs`. Check current Ultralytics APIs at runtime rather than assuming stale signatures. Warm once; log model/download readiness and inference milliseconds. Do not add LLM service, cloud billing, fine-tuning or photo storage by default.
5. Make a simple Python benchmark harness that reads consent-safe actual photos (not committed automatically), outputs CSV hits/misses/false positives/latency and supports a held-out split. Test a minimum sample set if user supplies it; if no pictures available, mark venue benchmark BLOCKED rather than inventing numbers. YOLOE A/B only on coordinator go-ahead.
6. Start Flask at port 8000, optionally bind to `0.0.0.0` on a trusted LAN when the user needs iPhone access. Do not publish to the internet or open firewall broadly. Request via coordinator a physical Safari `/health` test with actual laptop LAN IP. Check firewall only after server-local curl works.

## Tests to execute
- Health before/after ready; POST good JPEG; malformed bytes; wrong content type; too-large image; empty detections; normalized geometry; model exception; 100+ sequential no-memory-leak test if feasible; actual pretrained inference on one non-person image.
- `curl -s http://127.0.0.1:8000/health`; POST standard local sample; observe model name, response timing and exact JSON.
- Do not promise <3s until measured on target laptop. If slow, compare smaller input / prompts/prewarm before considering model swap. iPhone owns overall 3s request timeout.

## Deliverables
`backend/` runnable app, dependencies, run scripts/docs, unit tests, clearly separated mock/live modes, benchmarking tool, measured latency log and handoff instructions. Report exact host IP command for user to try, not fabricated LAN address. Never claim door accuracy without real samples.

## Worker handoff
Communicate through Orca worker preamble. Any user action (run on other laptop, photograph door sample with consent, iPhone Safari test) should go to coordinator via `orca orchestration ask` with clear steps. Finish with one `worker_done` containing Task+Dispatch IDs, outcome, commit SHA, files, tests passed/failed, actual live model loaded yes/no and blockers.

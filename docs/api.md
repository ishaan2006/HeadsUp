# HeadsUp frozen API contract — v2 bootstrap

Coordinator: confirm compatibility with any preexisting API, record agreement, and commit this contract BEFORE delegating workers. No worker changes fields without coordinator approval.

## GET /health

Response HTTP 200 JSON: `{"ok":true,"classes":["door","doorway","chair"],"ready":true,"model":"YOLO-World"}`. Only `ok` and `classes` required for v1 compatibility; `ready` recommended and must honestly reflect loaded/usable model. Different health status on unavailable model permitted if documented and iOS adapted. CORS unnecessary for native `URLSession`.

## POST /detect

- Content-Type: `image/jpeg`, raw JPEG body, upright top-left origin, longest side **<=640px**, one snapshot requested explicitly, not a live stream.
- Response: `{"objects":[{"label":"door","conf":0.81,"cx":0.70,"cy":0.45,"w":0.20,"h":0.60}],"ms":84}`; normalized center box relative to **submitted upright JPEG**. All numbers finite, bounded. `objects: []` means no confident detection. `ms` is server-side processing time in integer milliseconds.
- The native iOS client times out after **3 seconds** and measures its own round trip. Backend does not send speech, distance, direction, or raw depth.
- Errors: use JSON body with `error` stable short code/message and appropriate 4xx/5xx. Distinguish unavailable model from empty results. Coordinate exact error enum with iOS before adding other fields.
- iOS MUST freeze one RGB/depth/confidence/intrinsics/orientation/crop snapshot. Return boxes are mapped to the frozen snapshot (not a later live frame). Door box depth can include background: omit unreliable doorway range.
- `/health` and `/detect` only on trusted LAN. No internet exposure or default image retention. Debug images only with user/participant consent.

Example test:

```bash
curl -fsS http://127.0.0.1:8000/health
curl -X POST -H 'Content-Type: image/jpeg' --data-binary @samples/door1.jpg http://127.0.0.1:8000/detect
```

The sample command is illustrative; if `samples/door1.jpg` is not present, choose an actual consent-safe JPEG. Do not pretend a fixture file exists.

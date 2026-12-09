# HeadsUp local detector backend

The service implements the frozen `GET /health` and raw JPEG `POST /detect` contract. It does not store images or produce speech. The default mode is an explicitly labeled empty-result mock, so integration can proceed without suggesting model detections occurred.

## macOS or Windows setup

Python 3.11 or 3.12 is recommended for the live Ultralytics stack. From this directory:

```sh
python3 -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
source .venv/bin/activate
python -m pip install -r requirements.txt
```

Mock service (loopback only):

```sh
DETECTOR_MODE=mock python app.py
curl -fsS http://127.0.0.1:8000/health
curl -X POST -H 'Content-Type: image/jpeg' --data-binary @/path/to/consented.jpg http://127.0.0.1:8000/detect
```

PowerShell uses `$env:DETECTOR_MODE="mock"; python app.py`; use `curl.exe` on Windows. To allow a phone on the same trusted LAN, set `HOST=0.0.0.0` and `PORT=8000`, then use the laptop's LAN IP. Do not expose this port to the internet.

Live YOLO-World small (first run requires internet to fetch the Ultralytics checkpoint and CLIP text encoder weights, approximately 340 MB):

```sh
DETECTOR_MODE=live python app.py
```

Set `YOLO_WORLD_WEIGHTS` to select a local YOLO-World compatible checkpoint. Readiness stays false if import, checkpoint download, class setup, or warmup fails. Confirm `/health` reports `ready:true` and `YOLO-World small` before treating any result as live.

## Tests and benchmark

```sh
python -m unittest discover -s tests -v
```

`tools/benchmark.py` reads an explicitly prepared CSV (`image,split,expected_labels`) and emits one result row per image, including hits, misses, false positives, and latency. Keep consented images and annotations local; no venue dataset was supplied for this worker.

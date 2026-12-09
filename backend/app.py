"""Local Flask detector service. Mock mode is explicit and never masquerades as YOLO."""
from __future__ import annotations

import io
import logging
import math
import os
import threading
import time
from dataclasses import dataclass, field
from typing import Any

from flask import Flask, jsonify, request
from PIL import Image, UnidentifiedImageError

CLASSES = ["doorway", "door", "person", "chair", "table", "trash can", "exit sign", "stairs"]
MAX_BODY_BYTES = 5 * 1024 * 1024


class DetectorUnavailable(Exception):
    pass


class MockDetector:
    name = "MOCK (no image detections)"

    def predict(self, image: Image.Image) -> list[dict[str, Any]]:
        return []


class YoloWorldDetector:
    name = "YOLO-World small"

    def __init__(self, weights: str):
        try:
            from ultralytics import YOLO
            self.model = YOLO(weights)
            # YOLO-World API varies across releases; verify set_classes at runtime.
            if not callable(getattr(self.model, "set_classes", None)):
                raise RuntimeError("installed Ultralytics model has no set_classes API")
            self.model.set_classes(CLASSES)
            self.model.predict(Image.new("RGB", (64, 64)), verbose=False)
        except Exception as exc:
            raise DetectorUnavailable(f"YOLO-World initialization failed: {exc}") from exc

    def predict(self, image: Image.Image) -> list[dict[str, Any]]:
        try:
            result = self.model.predict(image, verbose=False)[0]
            width, height = image.size
            output = []
            for box in result.boxes:
                cls_id = int(box.cls.item())
                if not 0 <= cls_id < len(CLASSES):
                    continue
                x1, y1, x2, y2 = [float(v) for v in box.xyxy[0].tolist()]
                output.append({"label": CLASSES[cls_id], "conf": float(box.conf.item()),
                               "x1": x1 / width, "y1": y1 / height,
                               "x2": x2 / width, "y2": y2 / height})
            return output
        except Exception as exc:
            raise DetectorUnavailable("inference failed") from exc


@dataclass
class DetectorState:
    mode: str
    detector: Any = None
    ready: bool = False
    error: str | None = None
    lock: threading.Lock = field(default_factory=threading.Lock)

    def initialize(self) -> None:
        with self.lock:
            if self.mode == "mock":
                self.detector, self.ready = MockDetector(), True
                return
            try:
                self.detector = YoloWorldDetector(os.getenv("YOLO_WORLD_WEIGHTS", "yolov8s-worldv2.pt"))
                self.ready, self.error = True, None
                logging.info("Loaded and warmed %s", self.detector.name)
            except DetectorUnavailable as exc:
                self.detector, self.ready, self.error = None, False, str(exc)
                logging.exception("Detector unavailable")


def _center_extent(lo, hi):
    """Centre/extent rounded to 6 decimals without letting rounding push an edge outside [0, 1]."""
    extent = math.floor((hi - lo) * 1e6) / 1e6
    centre = round((lo + hi) / 2, 6)
    while extent > 0 and (centre - extent / 2 < 0 or centre + extent / 2 > 1):
        extent = round(extent - 2e-6, 6)
    return centre, max(0.0, extent)


def clean_boxes(predictions: list[dict[str, Any]]) -> list[dict[str, Any]]:
    objects = []
    for item in predictions:
        label, confidence = item.get("label"), item.get("conf")
        if label not in CLASSES or not isinstance(confidence, (int, float)) or not math.isfinite(confidence):
            continue
        try:
            x1, y1, x2, y2 = [float(item[k]) for k in ("x1", "y1", "x2", "y2")]
        except (KeyError, TypeError, ValueError):
            continue
        if not all(math.isfinite(v) for v in (x1, y1, x2, y2)):
            continue
        x1, y1, x2, y2 = [min(1.0, max(0.0, v)) for v in (x1, y1, x2, y2)]
        if x2 <= x1 or y2 <= y1:
            continue
        cx, w = _center_extent(x1, x2)
        cy, h = _center_extent(y1, y2)
        if w <= 0 or h <= 0:
            continue
        objects.append({"label": label, "conf": round(min(1.0, max(0.0, confidence)), 5),
                        "cx": cx, "cy": cy, "w": w, "h": h})
    return objects


def create_app(mode: str | None = None, detector_state: DetectorState | None = None,
               initialize: bool = True) -> Flask:
    app = Flask(__name__)
    app.config["MAX_CONTENT_LENGTH"] = MAX_BODY_BYTES
    selected_mode = mode or os.getenv("DETECTOR_MODE", "mock").lower()
    if selected_mode not in {"mock", "live"}:
        raise ValueError("DETECTOR_MODE must be 'mock' or 'live'")
    state = detector_state or DetectorState(selected_mode)
    if initialize:
        state.initialize()
    app.extensions["detector_state"] = state

    @app.get("/health")
    def health():
        return jsonify(ok=True, classes=CLASSES, ready=state.ready,
                       model=(state.detector.name if state.ready else "unavailable"))

    @app.post("/detect")
    def detect():
        started = time.perf_counter()
        if request.mimetype != "image/jpeg":
            return jsonify(error="content_type_must_be_image_jpeg"), 415
        if not state.ready or state.detector is None:
            return jsonify(error="model_unavailable"), 503
        raw = request.get_data(cache=False)
        if not raw:
            return jsonify(error="empty_body"), 400
        try:
            image = Image.open(io.BytesIO(raw))
            if image.format != "JPEG":
                return jsonify(error="invalid_jpeg"), 400
            if max(image.size) > 640:
                return jsonify(error="image_too_large_dimensions"), 413
            image.load()
            image = image.convert("RGB")
        except (UnidentifiedImageError, OSError, ValueError):
            return jsonify(error="invalid_jpeg"), 400
        try:
            objects = clean_boxes(state.detector.predict(image))
        except DetectorUnavailable:
            logging.exception("Detector inference failed")
            return jsonify(error="inference_unavailable"), 503
        elapsed_ms = max(0, int((time.perf_counter() - started) * 1000))
        logging.info("detect mode=%s count=%d ms=%d", state.mode, len(objects), elapsed_ms)
        return jsonify(objects=objects, ms=elapsed_ms)

    @app.errorhandler(413)
    def too_large(_error):
        return jsonify(error="body_too_large"), 413

    return app


if __name__ == "__main__":
    logging.basicConfig(level=logging.INFO)
    app = create_app()
    app.run(host=os.getenv("HOST", "127.0.0.1"), port=int(os.getenv("PORT", "8000")))

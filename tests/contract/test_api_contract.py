"""HeadsUp v2 API contract checks.

Configure HEADSUP_BASE_URL for a running server, or HEADSUP_APP_IMPORT as
``module:app`` / ``module:create_app`` for a Flask app. Service checks skip
explicitly when neither is available. No detector or physical hardware is run.
"""

from __future__ import annotations

import importlib
import json
import math
import os
from pathlib import Path
import statistics
import time
import unittest
import urllib.error
import urllib.request


def validate_health(payload: object) -> None:
    if not isinstance(payload, dict):
        raise AssertionError("health response must be a JSON object")
    if not isinstance(payload.get("ok"), bool):
        raise AssertionError("health.ok must be boolean")
    if not isinstance(payload.get("classes"), list) or not all(
        isinstance(label, str) for label in payload["classes"]
    ):
        raise AssertionError("health.classes must be a list of strings")
    if "ready" in payload and not isinstance(payload["ready"], bool):
        raise AssertionError("health.ready must be boolean when present")


def validate_detect(payload: object) -> None:
    if not isinstance(payload, dict):
        raise AssertionError("detect response must be a JSON object")
    if not isinstance(payload.get("objects"), list):
        raise AssertionError("detect.objects must be a list")
    ms = payload.get("ms")
    if isinstance(ms, bool) or not isinstance(ms, int) or ms < 0:
        raise AssertionError("detect.ms must be a nonnegative integer")
    for index, obj in enumerate(payload["objects"]):
        if not isinstance(obj, dict):
            raise AssertionError(f"objects[{index}] must be an object")
        if not isinstance(obj.get("label"), str) or not obj["label"]:
            raise AssertionError(f"objects[{index}].label must be a nonempty string")
        for key in ("conf", "cx", "cy", "w", "h"):
            value = obj.get(key)
            if isinstance(value, bool) or not isinstance(value, (int, float)):
                raise AssertionError(f"objects[{index}].{key} must be numeric")
            if not math.isfinite(value) or not 0 <= value <= 1:
                raise AssertionError(f"objects[{index}].{key} must be finite and in [0, 1]")
        if obj["w"] <= 0 or obj["h"] <= 0:
            raise AssertionError(f"objects[{index}] box dimensions must be positive")
        if obj["cx"] - obj["w"] / 2 < 0 or obj["cx"] + obj["w"] / 2 > 1:
            raise AssertionError(f"objects[{index}] horizontal box exceeds normalized image")
        if obj["cy"] - obj["h"] / 2 < 0 or obj["cy"] + obj["h"] / 2 > 1:
            raise AssertionError(f"objects[{index}] vertical box exceeds normalized image")


def decode_json(raw: bytes) -> object:
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise AssertionError("response body must be JSON") from exc


class ValidatorUnitTests(unittest.TestCase):
    """Local checker tests, independent of backend availability."""

    def test_accepts_contract_examples_and_empty_results(self) -> None:
        validate_health({"ok": True, "classes": ["door", "chair"], "ready": True})
        validate_detect({"objects": [], "ms": 0})
        validate_detect({"objects": [{"label": "door", "conf": 0.81,
                                       "cx": 0.70, "cy": 0.45, "w": 0.20,
                                       "h": 0.60}], "ms": 84})

    def test_rejects_nonfinite_or_out_of_range_boxes(self) -> None:
        for value in (float("nan"), float("inf"), -0.01, 1.01):
            with self.subTest(value=value), self.assertRaises(AssertionError):
                validate_detect({"objects": [{"label": "chair", "conf": 0.9,
                                              "cx": value, "cy": 0.5,
                                              "w": 0.2, "h": 0.2}], "ms": 1})

    def test_rejects_boxes_outside_submitted_image(self) -> None:
        with self.assertRaisesRegex(AssertionError, "horizontal box exceeds"):
            validate_detect({"objects": [{"label": "door", "conf": 0.9,
                                           "cx": 0.05, "cy": 0.5,
                                           "w": 0.2, "h": 0.3}], "ms": 1})


class ServiceContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.base_url = os.environ.get("HEADSUP_BASE_URL", "").rstrip("/")
        cls.client = None
        cls.skip_reason = "set HEADSUP_BASE_URL or HEADSUP_APP_IMPORT; backend is not present in this checkout"
        app_spec = os.environ.get("HEADSUP_APP_IMPORT")
        if app_spec:
            try:
                module_name, attribute = app_spec.split(":", 1)
                target = getattr(importlib.import_module(module_name), attribute)
                app = target() if attribute.startswith("create_") else target
                cls.client = app.test_client()
            except Exception as exc:  # configuration should fail loudly, not turn into a skip
                raise RuntimeError(f"could not load Flask app from {app_spec!r}: {exc}") from exc
        elif cls.base_url:
            cls.base_url = cls.base_url
        else:
            cls.skip = True

    def request(self, method: str, path: str, body: bytes | None = None,
                content_type: str | None = None) -> tuple[int, bytes, str]:
        if self.client is not None:
            response = self.client.open(path, method=method, data=body,
                                        content_type=content_type)
            return response.status_code, response.data, response.headers.get("Content-Type", "")
        req = urllib.request.Request(self.base_url + path, data=body, method=method)
        if content_type:
            req.add_header("Content-Type", content_type)
        try:
            with urllib.request.urlopen(req, timeout=5) as response:
                return response.status, response.read(), response.headers.get("Content-Type", "")
        except urllib.error.HTTPError as response:
            return response.code, response.read(), response.headers.get("Content-Type", "")
        except (urllib.error.URLError, TimeoutError) as exc:
            self.fail(f"configured service unavailable ({exc}); this is not a PASS")

    def require_service(self) -> None:
        if not self.base_url and self.client is None:
            self.skipTest(self.skip_reason)

    def test_health_contract(self) -> None:
        self.require_service()
        status, raw, _ = self.request("GET", "/health")
        self.assertEqual(status, 200, raw[:500])
        validate_health(decode_json(raw))

    def test_detect_response_schema(self) -> None:
        self.require_service()
        jpeg_path = os.environ.get("HEADSUP_TEST_JPEG")
        if not jpeg_path or not Path(jpeg_path).is_file():
            self.skipTest("set HEADSUP_TEST_JPEG to an available consent-safe JPEG fixture")
        jpeg = Path(jpeg_path).read_bytes()
        self.assertTrue(jpeg.startswith(b"\xff\xd8"), "fixture must be a JPEG")
        self.assertLessEqual(len(jpeg), 2_000_000, "fixture exceeds contract test upload cap")
        status, raw, _ = self.request("POST", "/detect", jpeg, "image/jpeg")
        self.assertEqual(status, 200, raw[:500])
        validate_detect(decode_json(raw))

    def test_malformed_jpeg_is_a_structured_client_error(self) -> None:
        self.require_service()
        status, raw, content_type = self.request("POST", "/detect", b"not a jpeg", "image/jpeg")
        self.assertGreaterEqual(status, 400, raw[:500])
        self.assertLess(status, 500, "malformed client input should not be a server failure")
        self.assertIn("json", content_type.lower())
        payload = decode_json(raw)
        self.assertIsInstance(payload, dict)
        self.assertIn("error", payload)

    def test_wrong_content_type_is_rejected(self) -> None:
        self.require_service()
        status, raw, content_type = self.request("POST", "/detect", b"anything", "text/plain")
        self.assertEqual(status, 415, raw[:500])
        self.assertIn("json", content_type.lower())
        self.assertEqual(decode_json(raw).get("error"), "content_type_must_be_image_jpeg")

    def test_zero_length_body_is_rejected(self) -> None:
        self.require_service()
        status, raw, content_type = self.request("POST", "/detect", b"", "image/jpeg")
        self.assertEqual(status, 400, raw[:500])
        self.assertIn("json", content_type.lower())
        self.assertEqual(decode_json(raw).get("error"), "empty_body")

    def test_oversized_body_is_rejected(self) -> None:
        self.require_service()
        status, raw, content_type = self.request("POST", "/detect", b"x" * (5 * 1024 * 1024 + 1), "image/jpeg")
        self.assertEqual(status, 413, raw[:500])
        self.assertIn("json", content_type.lower())
        self.assertEqual(decode_json(raw).get("error"), "body_too_large")

    def test_100_sequential_detect_calls_live_mode_timing(self) -> None:
        self.require_service()
        jpeg_path = os.environ.get("HEADSUP_TEST_JPEG")
        if not jpeg_path or not Path(jpeg_path).is_file():
            self.skipTest("set HEADSUP_TEST_JPEG to a synthetic non-person JPEG fixture")
        status, health_raw, _ = self.request("GET", "/health")
        self.assertEqual(status, 200, health_raw[:500])
        health = decode_json(health_raw)
        self.assertTrue(health.get("ready"), "live detector is not ready")
        model = str(health.get("model", ""))
        if "mock" in model.lower():
            self.skipTest("100-call timing is required in live mode; current service identifies as mock")
        jpeg = Path(jpeg_path).read_bytes()
        self.assertTrue(jpeg.startswith(b"\xff\xd8"), "fixture must be a JPEG")
        samples = []
        for _ in range(100):
            started = time.perf_counter()
            status, raw, _ = self.request("POST", "/detect", jpeg, "image/jpeg")
            samples.append((time.perf_counter() - started) * 1000)
            self.assertEqual(status, 200, raw[:500])
            validate_detect(decode_json(raw))
        ordered = sorted(samples)
        p50 = statistics.median(ordered)
        p95 = ordered[94]
        print(f"LIVE_100 sequential /detect round-trip ms: p50={p50:.2f}, p95={p95:.2f}, n={len(samples)}")


if __name__ == "__main__":
    unittest.main(verbosity=2)

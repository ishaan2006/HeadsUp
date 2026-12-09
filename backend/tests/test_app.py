import io
import math
import unittest

from PIL import Image

from app import CLASSES, DetectorState, create_app


class FakeDetector:
    name = "fake test detector"

    def __init__(self, results=None, error=False):
        self.results, self.error = results or [], error

    def predict(self, image):
        if self.error:
            from app import DetectorUnavailable
            raise DetectorUnavailable("test failure")
        return self.results


def jpeg(size=(80, 60)):
    out = io.BytesIO()
    Image.new("RGB", size, "white").save(out, format="JPEG")
    return out.getvalue()


class ApiTests(unittest.TestCase):
    def client(self, detector=None, ready=True):
        state = DetectorState("test", detector=detector, ready=ready)
        return create_app("mock", detector_state=state, initialize=False).test_client()

    def test_health_ready_and_unavailable(self):
        ready = self.client(FakeDetector()) .get("/health").get_json()
        self.assertTrue(ready["ready"])
        self.assertEqual(ready["classes"], CLASSES)
        unavailable = self.client(FakeDetector(), ready=False).get("/health").get_json()
        self.assertFalse(unavailable["ready"])

    def test_good_jpeg_empty_detections(self):
        response = self.client(FakeDetector()).post("/detect", data=jpeg(), content_type="image/jpeg")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.get_json()["objects"], [])
        self.assertIsInstance(response.get_json()["ms"], int)

    def test_normalized_clipped_center_box(self):
        detector = FakeDetector([{"label": "chair", "conf": 1.2, "x1": -.2, "y1": .2,
                                 "x2": 1.2, "y2": .8}])
        obj = self.client(detector).post("/detect", data=jpeg(), content_type="image/jpeg").get_json()["objects"][0]
        self.assertEqual(obj, {"label": "chair", "conf": 1.0, "cx": .5, "cy": .5, "w": 1.0, "h": .6})
        self.assertTrue(all(math.isfinite(v) for k, v in obj.items() if k != "label"))

    def test_bad_content_and_invalid_jpeg(self):
        client = self.client(FakeDetector())
        self.assertEqual(client.post("/detect", data=b"x", content_type="text/plain").status_code, 415)
        response = client.post("/detect", data=b"not jpeg", content_type="image/jpeg")
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.get_json(), {"error": "invalid_jpeg"})

    def test_oversized_dimensions_and_unavailable(self):
        client = self.client(FakeDetector())
        self.assertEqual(client.post("/detect", data=jpeg((641, 100)), content_type="image/jpeg").status_code, 413)
        self.assertEqual(self.client(FakeDetector(), ready=False).post(
            "/detect", data=jpeg(), content_type="image/jpeg").status_code, 503)

    def test_oversized_body_and_sequential_requests(self):
        client = self.client(FakeDetector())
        response = client.post("/detect", data=b"x" * (5 * 1024 * 1024 + 1), content_type="image/jpeg")
        self.assertEqual(response.status_code, 413)
        for _ in range(100):
            response = client.post("/detect", data=jpeg(), content_type="image/jpeg")
            self.assertEqual(response.status_code, 200)

    def test_inference_exception_is_structured(self):
        response = self.client(FakeDetector(error=True)).post("/detect", data=jpeg(), content_type="image/jpeg")
        self.assertEqual(response.status_code, 503)
        self.assertEqual(response.get_json(), {"error": "inference_unavailable"})


if __name__ == "__main__":
    unittest.main()


class BoxRoundingTests(unittest.TestCase):
    def test_rounding_never_pushes_an_edge_outside_the_image(self):
        import app as backend_app
        import random
        random.seed(7)
        for _ in range(20000):
            lo = random.random(); hi = min(1.0, lo + random.random() * (1 - lo))
            if hi <= lo:
                continue
            c, e = backend_app._center_extent(lo, hi)
            self.assertGreaterEqual(c - e / 2, -1e-9)
            self.assertLessEqual(c + e / 2, 1 + 1e-9)
        c, e = backend_app._center_extent(0.8242, 1.0)  # regression: right edge was 1.0000005
        self.assertLessEqual(c + e / 2, 1.0)

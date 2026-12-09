"""Run an annotated local image set and emit per-image hit/miss/FP/latency CSV."""
import argparse
import csv
import os
import sys
import time

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.dirname(__file__)))
from app import DetectorState, create_app


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("manifest", help="CSV columns: image,split,expected_labels (semicolon separated)")
    parser.add_argument("--split", default="heldout", choices=("train", "heldout", "all"))
    parser.add_argument("--output", default="benchmark.csv")
    args = parser.parse_args()
    os.environ["DETECTOR_MODE"] = "live"
    app = create_app(mode="live")
    state = app.extensions["detector_state"]
    if not state.ready:
        raise SystemExit("live model unavailable; benchmark not run")
    with open(args.manifest, newline="", encoding="utf-8") as f, open(args.output, "w", newline="", encoding="utf-8") as out:
        reader = csv.DictReader(f)
        writer = csv.DictWriter(out, fieldnames=["image", "split", "expected", "predicted", "hits", "misses", "false_positives", "latency_ms"])
        writer.writeheader()
        for row in reader:
            if args.split != "all" and row["split"] != args.split:
                continue
            start = time.perf_counter()
            image = Image.open(row["image"]).convert("RGB")
            image.thumbnail((640, 640))
            predicted = {x["label"] for x in state.detector.predict(image)}
            expected = {x.strip() for x in row["expected_labels"].split(";") if x.strip()}
            writer.writerow({"image": row["image"], "split": row["split"],
                             "expected": ";".join(sorted(expected)), "predicted": ";".join(sorted(predicted)),
                             "hits": ";".join(sorted(expected & predicted)), "misses": ";".join(sorted(expected - predicted)),
                             "false_positives": ";".join(sorted(predicted - expected)),
                             "latency_ms": round((time.perf_counter() - start) * 1000)})


if __name__ == "__main__":
    main()

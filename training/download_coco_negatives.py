"""Build a folder of non-copra photos for training the copra-presence detector.

The detector must learn what copra is NOT, so it needs unrelated photos: people, animals,
vehicles, food, furniture, streets... COCO val2017 is a convenient, freely available source.

This helper downloads a balanced sample (a few photos from every COCO category, plus some
general scenes) into %TEMP%/kopra_coco/negatives by default. It is only needed once; the
downloaded photos are reused by train_copra_detector.py.

Run (from the training folder):
    python download_coco_negatives.py
Then:
    python train_copra_detector.py

Options:
    --output DIR          where the photos go (default: %TEMP%/kopra_coco/negatives)
    --per-category N      photos per COCO category (default 14)
    --scenes N            extra general images (default 120)
    --workers N           parallel downloads (default 12)
"""
import argparse
import json
import os
import random
import tempfile
import urllib.request
import zipfile
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ANNOTATIONS_URL = "http://images.cocodataset.org/annotations/annotations_trainval2017.zip"
IMAGE_URL = "http://images.cocodataset.org/val2017/{:012d}.jpg"
ROOT = Path(tempfile.gettempdir()) / "kopra_coco"
DEFAULT_ANNOTATIONS = ROOT / "annotations" / "instances_val2017.json"
DEFAULT_OUTPUT = ROOT / "negatives"
SEED = 20261116


def ensure_annotations(path: Path) -> None:
    if path.is_file():
        print(f"Using existing annotations: {path}")
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    archive = path.parent.parent / "annotations_trainval2017.zip"
    if not archive.is_file():
        print(f"Downloading COCO annotations (~240 MB) to {archive} ...")
        request = urllib.request.Request(
            ANNOTATIONS_URL, headers={"User-Agent": "KopraGrade-detector-training/1.0"}
        )
        with urllib.request.urlopen(request, timeout=300) as response:
            archive.write_bytes(response.read())
    print("Extracting instances_val2017.json ...")
    with zipfile.ZipFile(archive) as zf:
        member = "annotations/instances_val2017.json"
        with zf.open(member) as src, path.open("wb") as dst:
            dst.write(src.read())


def fetch(item: tuple[int, str], output: Path) -> str:
    image_id, _label = item
    target = output / f"{image_id:012d}.jpg"
    if target.is_file() and target.stat().st_size > 1000:
        return target.name
    request = urllib.request.Request(
        IMAGE_URL.format(image_id),
        headers={"User-Agent": "KopraGrade-detector-training/1.0"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        target.write_bytes(response.read())
    return target.name


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--annotations", type=Path, default=DEFAULT_ANNOTATIONS)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--per-category", type=int, default=14)
    parser.add_argument("--scenes", type=int, default=120)
    parser.add_argument("--workers", type=int, default=12)
    args = parser.parse_args()

    ensure_annotations(args.annotations)
    args.output.mkdir(parents=True, exist_ok=True)

    data = json.loads(args.annotations.read_text(encoding="utf-8"))
    categories = {c["id"]: c["name"] for c in data["categories"]}
    images = {im["id"]: im for im in data["images"]}
    by_category = defaultdict(list)
    for annotation in data["annotations"]:
        by_category[annotation["category_id"]].append(annotation["image_id"])

    rng = random.Random(SEED)
    selected: dict[int, str] = {}
    for category_id in sorted(by_category):
        ids = sorted(set(by_category[category_id]))
        rng.shuffle(ids)
        for image_id in ids[: args.per_category]:
            selected[image_id] = categories[category_id]

    for image_id in rng.sample(sorted(images), min(args.scenes, len(images))):
        selected.setdefault(image_id, "scene")

    print(f"Selected {len(selected)} photos across {len(set(selected.values()))} labels.")
    downloaded = 0
    failed = 0
    with ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = [pool.submit(fetch, item, args.output) for item in selected.items()]
        for done, future in enumerate(as_completed(futures), start=1):
            try:
                future.result()
                downloaded += 1
            except Exception as exc:  # noqa: BLE001 - one broken download should not stop the rest
                failed += 1
                print(f"  failed: {exc}")
            if done % 100 == 0:
                print(f"  {done}/{len(futures)} processed")

    labels_file = args.output.parent / "negatives_labels.json"
    labels_file.write_text(json.dumps(selected, indent=2), encoding="utf-8")
    print(f"Done: {downloaded} downloaded, {failed} failed.")
    print(f"Photos: {args.output}")
    print(f"Labels: {labels_file}")


if __name__ == "__main__":
    main()

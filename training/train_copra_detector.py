"""Train the copra-presence detector used BEFORE the drying-grade classifier.

Why a second model?
-------------------
The three-class model must always choose one of "Well-Dried", "Moderately Dried" or
"Poorly Dried". If somebody uploads a dog, a person or a plate of food, the best it can do is
guess. The detector answers the earlier question - "is this actually a photo of copra?" - and
the API refuses to grade when the answer is no.

How it works
------------
The saved grade model already contains a MobileNetV2 backbone. Its pooled layer produces 1280
numbers per photo. We reuse EXACTLY that vector (same preprocessing as the API), then train a
small logistic-regression head on top:

    positive class = real copra photos from training/dataset/{train,val}
    negative class = unrelated photos (COCO val2017 by default)

At prediction time the API only has to run the backbone once: the same features feed the
detector, and if the photo contains copra they also feed the grade classifier.

Dataset
-------
Positives:  training/dataset/train/{Well-Dried,Moderately Dried,Poorly Dried}
Negatives:  --negatives DIR   (default: %TEMP%/kopra_coco/negatives, see below)
            Any folder of JPG/PNG photos without copra works (people, animals, vehicles, food...).
            A quick way to build one on Windows:
                python training/download_coco_negatives.py
Evaluation: the val/ and test/ splits of the copra dataset, plus a held-out part of the
            negatives, are never used for fitting.

Run (from the training folder):
    python train_copra_detector.py

Output:
    backend/model/copra_detector.json
Restart the API afterwards. If the file is missing and COPRA_DETECTION_REQUIRED=true, the API
answers 503 instead of guessing a grade - by design.
"""
import argparse
import json
import os
import random
import tempfile
from datetime import datetime, timezone
from pathlib import Path

os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
os.environ.setdefault("TF_ENABLE_ONEDNN_OPTS", "0")

import cv2
import numpy as np
import tensorflow as tf
from PIL import Image, ImageOps
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import roc_auc_score

import model_def

DATA = Path(__file__).resolve().parent / "dataset"
DEFAULT_NEGATIVES = Path(tempfile.gettempdir()) / "kopra_coco" / "negatives"
DEFAULT_OUTPUT = model_def.MODEL_DIR / "copra_detector.json"
IMAGE_SUFFIXES = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}
BATCH_SIZE = 32
SEED = 42


def list_images(folder: Path) -> list[Path]:
    if not folder.is_dir():
        raise SystemExit(f"Folder not found: {folder}")
    return sorted(p for p in folder.iterdir() if p.is_file() and p.suffix.lower() in IMAGE_SUFFIXES)


def load_image(path: Path) -> np.ndarray | None:
    """Bytes -> 224x224 RGB float32, exactly like backend/app/services/image_utils.py."""
    try:
        with Image.open(path) as img:
            img.load()
            rgb = ImageOps.exif_transpose(img).convert("RGB")
            pixels = np.asarray(rgb, dtype=np.uint8)
        if pixels.ndim != 3 or pixels.shape[2] != 3:
            return None
        return cv2.resize(pixels, model_def.IMG_SIZE, interpolation=cv2.INTER_LINEAR)
    except Exception:  # noqa: BLE001 - a broken photo is skipped, never fatal
        return None


def build_feature_model(model: tf.keras.Model) -> tf.keras.Model:
    pooling = next(
        (layer for layer in model.layers if layer.__class__.__name__ == "GlobalAveragePooling2D"),
        None,
    )
    if pooling is None:
        raise SystemExit(
            "The grade model has no GlobalAveragePooling2D layer. Retrain it with training/train_model.py."
        )
    # A bare tensor, not `model.inputs` (a one-item list), otherwise Keras 3 warns on every
    # call that the structure of `inputs` doesn't match the expected structure.
    model_inputs = model.input if len(model.inputs) == 1 else model.inputs
    return tf.keras.Model(model_inputs, pooling.output)


def extract_features(feature_model: tf.keras.Model, paths: list[Path], label: str) -> tuple[np.ndarray, int]:
    rows: list[np.ndarray] = []
    skipped = 0
    batch: list[np.ndarray] = []
    total = len(paths)
    for index, path in enumerate(paths, start=1):
        image = load_image(path)
        if image is None:
            skipped += 1
            continue
        batch.append(image)
        if len(batch) == BATCH_SIZE or index == total:
            batch_array = np.asarray(batch, dtype="float32")
            features = feature_model(batch_array, training=False)
            rows.extend(np.asarray(features, dtype=np.float32))
            done = min(index, total)
            print(f"\r  {label}: {done}/{total} photos", end="", flush=True)
            batch = []
    print()
    if not rows:
        raise SystemExit(f"No readable photos found for {label}.")
    if skipped:
        print(f"  skipped {skipped} unreadable photo(s) in {label}")
    return np.asarray(rows, dtype=np.float64), skipped


def balanced_accuracy(y_true: np.ndarray, y_pred: np.ndarray) -> float:
    scores = []
    for value in (0, 1):
        mask = y_true == value
        if mask.any():
            scores.append(float((y_pred[mask] == value).mean()))
    return float(np.mean(scores)) if scores else 0.0


def choose_threshold(y_true: np.ndarray, probabilities: np.ndarray, min_recall: float) -> tuple[float, dict]:
    """Prefer the best negative rejection among thresholds that keep enough positive recall.

    Rejecting a real copra photo is worse than letting an unrelated photo through (the second
    stage and the confidence floor still exist), so positive recall has priority.
    """
    candidates = np.round(np.arange(0.05, 0.96, 0.01), 2)
    rows = []
    for threshold in candidates:
        predicted = (probabilities >= threshold).astype(int)
        positive_recall = float((predicted[y_true == 1] == 1).mean())
        negative_rejection = float((predicted[y_true == 0] == 0).mean())
        rows.append((float(threshold), positive_recall, negative_rejection))

    eligible = [row for row in rows if row[1] >= min_recall]
    pool = eligible or rows
    # Highest negative rejection first; on a tie take the threshold closest to 0.5 (stable).
    threshold, positive_recall, negative_rejection = max(
        pool, key=lambda row: (round(row[2], 4), -abs(row[0] - 0.5))
    )
    return threshold, {
        "positive_recall": round(positive_recall, 4),
        "negative_rejection": round(negative_rejection, 4),
    }


def report(name: str, y_true: np.ndarray, probabilities: np.ndarray, threshold: float) -> dict:
    predicted = (probabilities >= threshold).astype(int)
    positives = y_true == 1
    negatives = y_true == 0
    metrics = {
        "photos": int(len(y_true)),
        "copra_photos": int(positives.sum()),
        "negative_photos": int(negatives.sum()),
        "positive_recall": round(float((predicted[positives] == 1).mean()), 4) if positives.any() else None,
        "negative_rejection": round(float((predicted[negatives] == 0).mean()), 4) if negatives.any() else None,
        "balanced_accuracy": round(balanced_accuracy(y_true, predicted), 4),
        "roc_auc": None,
    }
    if positives.any() and negatives.any():
        metrics["roc_auc"] = round(float(roc_auc_score(y_true, probabilities)), 4)
    print(f"{name}:")
    for key, value in metrics.items():
        print(f"  {key}: {value}")
    return metrics


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--negatives", type=Path, default=DEFAULT_NEGATIVES, help="folder of non-copra photos")
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    parser.add_argument("--min-positive-recall", type=float, default=0.98, help="recall floor when picking the threshold")
    parser.add_argument("--negative-train-ratio", type=float, default=0.70)
    parser.add_argument("--negative-val-ratio", type=float, default=0.15)
    args = parser.parse_args()

    random.seed(SEED)

    if not model_def.MODEL_FILE.is_file():
        raise SystemExit(f"Grade model not found: {model_def.MODEL_FILE}\nRun training/train_model.py first.")

    negative_paths = list_images(args.negatives)
    if len(negative_paths) < 50:
        raise SystemExit(
            f"Only {len(negative_paths)} negative photos in {args.negatives}. "
            "Use at least a few hundred unrelated photos (people, animals, food, streets...)."
        )
    random.shuffle(negative_paths)
    train_end = int(len(negative_paths) * args.negative_train_ratio)
    val_end = train_end + int(len(negative_paths) * args.negative_val_ratio)
    negatives_train = negative_paths[:train_end]
    negatives_val = negative_paths[train_end:val_end]
    negatives_test = negative_paths[val_end:]

    positives_train: list[Path] = []
    for grade in model_def.CLASS_NAMES:
        folder = DATA / "train" / grade
        found = list_images(folder)
        if not found:
            raise SystemExit(f"No training photos for {grade!r} in {folder}")
        positives_train.extend(found)
        print(f"  train/{grade}: {len(found)} photos")

    positives_val: list[Path] = []
    positives_test: list[Path] = []
    for split, target in (("val", positives_val), ("test", positives_test)):
        for grade in model_def.CLASS_NAMES:
            target.extend(list_images(DATA / split / grade))

    print(
        f"\nPositives: {len(positives_train)} train, {len(positives_val)} val, {len(positives_test)} test\n"
        f"Negatives: {len(negatives_train)} train, {len(negatives_val)} val, {len(negatives_test)} test\n"
    )

    print(f"Loading grade model: {model_def.MODEL_FILE}")
    model = tf.keras.models.load_model(model_def.MODEL_FILE, compile=False)
    feature_model = build_feature_model(model)

    x_train_pos, _ = extract_features(feature_model, positives_train, "copra train")
    x_train_neg, _ = extract_features(feature_model, negatives_train, "negative train")
    x_val_pos, _ = extract_features(feature_model, positives_val, "copra val")
    x_val_neg, _ = extract_features(feature_model, negatives_val, "negative val")
    x_test_pos, _ = extract_features(feature_model, positives_test, "copra test")
    x_test_neg, _ = extract_features(feature_model, negatives_test, "negative test")

    mean = x_train_pos.mean(axis=0)
    scale = x_train_pos.std(axis=0)
    scale[scale < 1e-6] = 1.0

    def normalise(features: np.ndarray) -> np.ndarray:
        return (features - mean) / scale

    x_train = np.vstack([normalise(x_train_pos), normalise(x_train_neg)])
    y_train = np.concatenate([np.ones(len(x_train_pos)), np.zeros(len(x_train_neg))])
    x_val = np.vstack([normalise(x_val_pos), normalise(x_val_neg)])
    y_val = np.concatenate([np.ones(len(x_val_pos)), np.zeros(len(x_val_neg))])

    best = None
    for regularisation in (0.01, 0.03, 0.1, 0.3, 1.0, 3.0):
        candidate = LogisticRegression(
            C=regularisation,
            max_iter=5000,
            class_weight="balanced",
            solver="lbfgs",
            random_state=SEED,
        )
        candidate.fit(x_train, y_train)
        probability = candidate.predict_proba(x_val)[:, 1]
        score = balanced_accuracy(y_val, (probability >= 0.5).astype(int))
        print(f"C={regularisation:<5} validation balanced accuracy @0.5: {score:.4f}")
        if best is None or score > best[0]:
            best = (score, regularisation, candidate)
    _, regularisation, classifier = best
    print(f"\nSelected C={regularisation}")

    val_probability = classifier.predict_proba(x_val)[:, 1]
    threshold, threshold_metrics = choose_threshold(y_val, val_probability, args.min_positive_recall)
    print(f"Threshold: {threshold:.2f}  {threshold_metrics}")

    val_metrics = report("Validation", y_val, val_probability, threshold)
    test_x = np.vstack([normalise(x_test_pos), normalise(x_test_neg)])
    test_y = np.concatenate([np.ones(len(x_test_pos)), np.zeros(len(x_test_neg))])
    test_metrics = report("Test (never used for fitting)", test_y, classifier.predict_proba(test_x)[:, 1], threshold)

    artifact = {
        "format": "kopragrade-copra-detector-v1",
        "trained_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "threshold": round(threshold, 2),
        "mean": [float(v) for v in mean],
        "scale": [float(v) for v in scale],
        "coef": [float(v) for v in classifier.coef_[0]],
        "intercept": float(classifier.intercept_[0]),
        "feature_size": int(mean.size),
        "regularisation_c": float(regularisation),
        "positive_recall": val_metrics["positive_recall"],
        "negative_rejection": val_metrics["negative_rejection"],
        "metrics": {"validation": val_metrics, "test": test_metrics},
        "training": {
            "copra_photos": int(len(positives_train)),
            "negative_photos": int(len(negatives_train)),
            "copra_source": "training/dataset/train",
            "negative_source": str(args.negatives),
            "seed": SEED,
        },
        "model_file": model_def.MODEL_FILE.name,
    }

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(artifact), encoding="utf-8")
    print(f"\nSaved {args.output}")
    print("Restart the API so it loads the new detector.")


if __name__ == "__main__":
    main()

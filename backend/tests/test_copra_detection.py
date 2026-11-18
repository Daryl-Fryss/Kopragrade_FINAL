"""Unit tests for the copra-presence detector (no database needed)."""
import json
import warnings

import numpy as np
import pytest

from app.services.copra_detection import CopraDetectionUnavailable, CopraPresenceDetector


def write_artifact(path, *, features=8, threshold=0.5, coef=None, intercept=0.0, scale=None, fmt="kopragrade-copra-detector-v1"):
    data = {
        "format": fmt,
        "mean": [0.0] * features,
        "scale": scale if scale is not None else [1.0] * features,
        "coef": coef if coef is not None else [0.0] * features,
        "intercept": intercept,
        "threshold": threshold,
        "trained_at": "2026-11-16T00:00:00+00:00",
        "positive_recall": 0.99,
        "negative_rejection": 0.95,
    }
    path.write_text(json.dumps(data), encoding="utf-8")
    return path


def test_missing_detector_is_reported_without_crashing(tmp_path):
    detector = CopraPresenceDetector(tmp_path / "copra_detector.json")
    detector.load()
    assert not detector.loaded
    assert "train_copra_detector.py" in detector.error


def test_detector_scores_and_applies_the_threshold(tmp_path):
    path = write_artifact(tmp_path / "d.json", coef=[1.0] + [0.0] * 7, intercept=0.0)
    detector = CopraPresenceDetector(path)
    detector.load()
    assert detector.loaded and detector.error is None

    negative = detector.check(np.zeros(8))
    assert negative.probability == pytest.approx(0.5)
    assert negative.is_copra is True  # exactly at the threshold counts as copra

    positive = detector.check(np.array([2.0] + [0.0] * 7))
    assert positive.probability > 0.85 and positive.is_copra


def test_threshold_override_wins(tmp_path):
    path = write_artifact(tmp_path / "d.json", coef=[1.0] + [0.0] * 7)
    detector = CopraPresenceDetector(path, threshold_override=0.9)
    detector.load()
    assert detector.threshold == 0.9
    assert detector.check(np.zeros(8)).is_copra is False


def test_wrong_feature_count_is_an_error(tmp_path):
    detector = CopraPresenceDetector(write_artifact(tmp_path / "d.json"))
    detector.load()
    with pytest.raises(CopraDetectionUnavailable, match="expects 8 features"):
        detector.score(np.zeros(7))


@pytest.mark.parametrize(
    "kwargs",
    [
        {"fmt": "something-else"},
        {"scale": [0.0] * 8},
        {"coef": [0.0] * 7},
        {"threshold": 1.2},
    ],
)
def test_invalid_artifacts_are_rejected(tmp_path, kwargs):
    path = write_artifact(tmp_path / "bad.json", **kwargs)
    detector = CopraPresenceDetector(path)
    detector.load()
    assert not detector.loaded
    assert detector.error
    with pytest.raises(CopraDetectionUnavailable):
        detector.score(np.zeros(8))


def test_classifier_detects_copra_with_a_tiny_feature_model(tmp_path):
    tf = pytest.importorskip("tensorflow")

    def build(detector_intercept):
        inputs = tf.keras.Input(shape=(224, 224, 3))
        x = tf.keras.layers.Conv2D(8, (1, 1), use_bias=False)(inputs)
        x = tf.keras.layers.GlobalAveragePooling2D()(x)
        outputs = tf.keras.layers.Dense(3, activation="softmax")(x)
        model = tf.keras.Model(inputs, outputs)
        model.save(tmp_path / "m.keras")
        (tmp_path / "names.json").write_text(json.dumps(["Well-Dried", "Moderately Dried", "Poorly Dried"]))
        write_artifact(tmp_path / "d.json", intercept=detector_intercept)
        return model

    build(5.0)
    from app.services.classifier import CopraClassifier
    from app.services.image_utils import preprocess_image
    from tests.conftest import make_jpeg

    classifier = CopraClassifier(tmp_path / "m.keras", tmp_path / "names.json", detector_path=tmp_path / "d.json")
    with warnings.catch_warnings(record=True) as caught:
        warnings.simplefilter("always")
        classifier.load()
        assert classifier.loaded and classifier.detector_loaded
        detection = classifier.detect_copra(preprocess_image(make_jpeg()))

    # Keras 3 warns on every call when the feature model was built from `model.inputs` (a list)
    # but is called with a single tensor. Regression guard for that noisy startup warning.
    mismatch = [w for w in caught if "doesn't match the expected structure" in str(w.message)]
    assert not mismatch, str(mismatch[0].message)
    assert detection.is_copra is True and detection.probability > 0.9

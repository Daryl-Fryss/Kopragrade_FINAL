"""Copra-presence detection - the gate that runs BEFORE quality classification.

The quality model only knows the three drying grades; if it is shown a dog, a person or a
plate of food it still has to pick one of them. To avoid presenting such a prediction as a
copra grade, a separate detector is trained on:
  * real copra photos from training/dataset (positive class), and
  * unrelated photos - people, animals, vehicles, food, rooms, streets (negative class).

The detector uses the feature vector produced by the copra model's MobileNetV2 backbone,
followed by a small logistic-regression head (weights in backend/model/copra_detector.json).
Training:  python training/train_copra_detector.py

If the detector file is missing, the API refuses to grade when COPRA_DETECTION_REQUIRED=true
(the default). It never silently falls back to "guess a grade anyway".
"""
import json
import logging
import math
from dataclasses import dataclass
from pathlib import Path

import numpy as np

logger = logging.getLogger("kopragrade")


class CopraDetectionUnavailable(Exception):
    """The detector file is missing or could not be used."""


@dataclass(frozen=True)
class CopraDetection:
    is_copra: bool
    probability: float  # 0-1
    threshold: float


class CopraPresenceDetector:
    """Loads the small logistic head and scores a MobileNetV2 feature vector."""

    def __init__(self, artifact_path: Path, threshold_override: float | None = None) -> None:
        self.artifact_path = artifact_path
        self.threshold_override = threshold_override
        self.error: str | None = None
        self._mean: np.ndarray | None = None
        self._scale: np.ndarray | None = None
        self._coef: np.ndarray | None = None
        self._intercept: float = 0.0
        self._threshold: float = 0.5
        self.metadata: dict = {}

    @property
    def loaded(self) -> bool:
        return self._coef is not None

    @property
    def threshold(self) -> float:
        if self.threshold_override is not None:
            return self.threshold_override
        return self._threshold

    def load(self) -> None:
        """Never raises: stores the reason in self.error and logs it."""
        self._mean = self._scale = self._coef = None
        self.error = None
        if not self.artifact_path.is_file():
            self.error = (
                f"Copra detector not found ({self.artifact_path.name}). Run "
                "train_copra_detector.py in the training/ folder to create it (README Step 3C)."
            )
            logger.warning(self.error)
            return

        try:
            data = json.loads(self.artifact_path.read_text(encoding="utf-8"))
            if data.get("format") != "kopragrade-copra-detector-v1":
                raise ValueError("unknown detector file format")
            mean = np.asarray(data["mean"], dtype=np.float64)
            scale = np.asarray(data["scale"], dtype=np.float64)
            coef = np.asarray(data["coef"], dtype=np.float64)
            intercept = float(data["intercept"])
            threshold = float(data.get("threshold", 0.5))
            if not (mean.ndim == scale.ndim == coef.ndim == 1):
                raise ValueError("detector arrays must be one-dimensional")
            if not (len(mean) == len(scale) == len(coef)):
                raise ValueError("detector arrays have different lengths")
            if len(coef) < 8 or not np.all(np.isfinite(coef)):
                raise ValueError("detector weights are not valid")
            if not np.all(np.isfinite(mean)) or not np.all(np.isfinite(scale)):
                raise ValueError("detector normalisation values are not valid")
            if np.any(scale <= 0) or not math.isfinite(intercept) or not (0.0 < threshold < 1.0):
                raise ValueError("detector values are not valid")

            self._mean, self._scale, self._coef = mean, scale, coef
            self._intercept, self._threshold = intercept, threshold
            self.metadata = {
                "trained_at": data.get("trained_at"),
                "positive_recall": data.get("positive_recall"),
                "negative_rejection": data.get("negative_rejection"),
                "feature_size": len(coef),
            }
            logger.info(
                "Copra detector loaded from %s (threshold %.2f)", self.artifact_path, self.threshold
            )
        except Exception as exc:  # noqa: BLE001
            self.error = f"The copra detector could not be loaded: {exc}"
            logger.exception("Copra detector loading failed")

    def score(self, features: np.ndarray) -> float:
        if not self.loaded:
            raise CopraDetectionUnavailable(self.error or "The copra detector is not loaded.")
        vector = np.asarray(features, dtype=np.float64).reshape(-1)
        if vector.size != self._coef.size:
            raise CopraDetectionUnavailable(
                f"The copra detector expects {self._coef.size} features, got {vector.size}. "
                "Retrain it with python training/train_copra_detector.py."
            )
        if not np.all(np.isfinite(vector)):
            raise CopraDetectionUnavailable("The image features are not valid.")
        normalised = (vector - self._mean) / self._scale
        logit = float(normalised @ self._coef + self._intercept)
        logit = max(-30.0, min(30.0, logit))
        return 1.0 / (1.0 + math.exp(-logit))

    def check(self, features: np.ndarray) -> CopraDetection:
        probability = self.score(features)
        threshold = self.threshold
        return CopraDetection(
            is_copra=probability >= threshold,
            probability=round(probability, 6),
            threshold=threshold,
        )

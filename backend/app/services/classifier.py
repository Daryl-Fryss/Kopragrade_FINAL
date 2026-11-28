"""Runs the copra model: ONNX Runtime (default, small) or Keras (legacy).

The ONNX path is used when MODEL_PATH points at a .onnx file. It produces the same
answers as the Keras model, but needs a fraction of the memory, which lets the
service run on a free 512 MB host. The Keras path is kept for local experiments.
"""
import json
import logging
import threading
from pathlib import Path

import numpy as np

from ..constants import GRADES, NOT_COPRA
from .copra_detection import CopraDetection, CopraDetectionUnavailable, CopraPresenceDetector

logger = logging.getLogger("kopragrade")


class ModelNotAvailable(Exception):
    """The trained model is not loaded."""


class CopraClassifier:
    def __init__(
        self,
        model_path: Path,
        class_names_path: Path,
        detector_path: Path | None = None,
        detector_threshold: float | None = None,
    ) -> None:
        self.model_path = model_path
        self.class_names_path = class_names_path
        self.detector = (
            CopraPresenceDetector(detector_path, threshold_override=detector_threshold)
            if detector_path is not None
            else None
        )
        self.error: str | None = None
        self._lock = threading.Lock()

        self._use_onnx = model_path.suffix.lower() == ".onnx"
        self._session = None
        self._probs_output: str | None = None
        self._features_output: str | None = None

        self._model = None
        self._feature_model = None
        self._class_names: list[str] = []

    # ------------------------------------------------------------------ status
    @property
    def loaded(self) -> bool:
        return self._session is not None or self._model is not None

    @property
    def detector_loaded(self) -> bool:
        if self.detector is None or not self.detector.loaded or not self.loaded:
            return False
        if self._use_onnx:
            return self._features_output is not None
        return self._feature_model is not None

    @property
    def detector_error(self) -> str | None:
        if self.detector is None:
            return "No copra detector is configured."
        if not self.detector.loaded:
            return self.detector.error
        if not self.loaded:
            return self.error or "The quality model is not loaded."
        if self._use_onnx:
            if self._features_output is None:
                return "The ONNX model does not expose the feature output the detector needs."
            return None
        if self._feature_model is None:
            return "The copra model does not expose the feature layer the detector needs."
        return None

    # ------------------------------------------------------------------ loading
    def load(self) -> None:
        """Never raises: on a problem it stores the reason in self.error and logs it."""
        self._session = None
        self._model = None
        self._feature_model = None
        self.error = None

        if self.detector is not None:
            self.detector.load()

        if not self.model_path.is_file() or not self.class_names_path.is_file():
            self.error = (
                f"Model files not found ({self.model_path.name}, {self.class_names_path.name}). "
                "Train the model or copy the exported artifacts into backend/model."
            )
            logger.warning(self.error)
            return

        try:
            names = json.loads(self.class_names_path.read_text(encoding="utf-8"))
            allowed = (sorted(GRADES), sorted([*GRADES, NOT_COPRA]))
            if not isinstance(names, list) or sorted(names) not in allowed:
                raise ValueError(
                    f"class_names.json must contain exactly these names: {list(GRADES)} "
                    f'(optionally plus "{NOT_COPRA}")'
                )
            self._class_names = names
        except Exception as exc:  # noqa: BLE001
            self.error = f"The class names could not be read: {exc}"
            logger.exception("class_names.json is invalid")
            return

        if self._use_onnx:
            self._load_onnx()
        else:
            self._load_keras()

    def _load_onnx(self) -> None:
        try:
            import onnxruntime as ort

            options = ort.SessionOptions()
            options.intra_op_num_threads = 1
            options.inter_op_num_threads = 1
            session = ort.InferenceSession(
                str(self.model_path),
                sess_options=options,
                providers=["CPUExecutionProvider"],
            )
            outputs = session.get_outputs()
            probs = next((o.name for o in outputs if o.shape and o.shape[-1] == len(self._class_names)), None)
            feats = next((o.name for o in outputs if o.shape and o.shape[-1] and o.shape[-1] > 100), None)
            if probs is None:
                raise ValueError("the ONNX model has no class-probability output")
            self._session = session
            self._probs_output = probs
            self._features_output = feats
            # warm-up so the first real request is not slow
            session.run([probs], {session.get_inputs()[0].name:
                                  np.zeros((1, 224, 224, 3), dtype="float32")})
            logger.info(
                "ONNX model loaded from %s (classes: %s, features: %s)",
                self.model_path, probs, feats,
            )
        except Exception as exc:  # noqa: BLE001
            self.error = f"The ONNX model could not be loaded: {exc}"
            logger.exception("ONNX model loading failed")

    def _load_keras(self) -> None:
        try:
            import os

            # Quiet TensorFlow before it is imported (both lines must run first).
            os.environ.setdefault("TF_CPP_MIN_LOG_LEVEL", "2")
            os.environ.setdefault("TF_ENABLE_ONEDNN_OPTS", "0")
            import tensorflow as tf

            model = tf.keras.models.load_model(self.model_path, compile=False)
            if int(model.output_shape[-1]) != len(self._class_names):
                raise ValueError("The model output size does not match class_names.json.")

            pooling = next(
                (layer for layer in model.layers
                 if layer.__class__.__name__ == "GlobalAveragePooling2D"),
                None,
            )
            feature_model = None
            if pooling is not None:
                model_inputs = model.input if len(model.inputs) == 1 else model.inputs
                feature_model = tf.keras.Model(model_inputs, pooling.output)
                feature_model(np.zeros((1, 224, 224, 3), dtype="float32"), training=False)

            model(np.zeros((1, 224, 224, 3), dtype="float32"), training=False)
            self._model = model
            self._feature_model = feature_model
            logger.info("Keras model loaded from %s", self.model_path)
        except Exception as exc:  # noqa: BLE001
            self.error = f"The model could not be loaded: {exc}"
            logger.exception("Model loading failed")

    # ------------------------------------------------------------------ inference
    def predict(self, batch: np.ndarray) -> tuple[str, float]:
        """batch: (1, 224, 224, 3) float32, values 0-255. Returns (class name, confidence 0-100)."""
        probabilities = self._probabilities(batch)
        if not np.all(np.isfinite(probabilities)):
            raise RuntimeError("The model returned an invalid result.")
        best = int(np.argmax(probabilities))
        confidence = round(float(probabilities[best]) * 100, 2)
        return self._class_names[best], min(max(confidence, 0.0), 100.0)

    def _probabilities(self, batch: np.ndarray) -> np.ndarray:
        if self._session is not None:
            probs = self._session.run(
                [self._probs_output], {self._session.get_inputs()[0].name: batch}
            )[0][0]
            return np.asarray(probs)
        if self._model is None:
            raise ModelNotAvailable(self.error or "The model is not loaded.")
        with self._lock:  # one prediction at a time keeps TensorFlow simple and safe
            return np.asarray(self._model(batch, training=False))[0]

    def features(self, batch: np.ndarray) -> np.ndarray:
        """The pooled feature vector for one 224x224 photo."""
        if self._session is not None:
            if self._features_output is None:
                raise CopraDetectionUnavailable("The model has no feature output for detection.")
            return np.asarray(
                self._session.run(
                    [self._features_output], {self._session.get_inputs()[0].name: batch}
                )[0][0]
            )
        if self._feature_model is None:
            raise CopraDetectionUnavailable("The copra model has no feature layer for detection.")
        with self._lock:
            return np.asarray(self._feature_model(batch, training=False))[0]

    def detect_copra(self, batch: np.ndarray) -> CopraDetection:
        """Whether this photo actually contains copra. Raises if detection is unavailable."""
        if not self.loaded:
            raise ModelNotAvailable(self.error or "The model is not loaded.")
        if self.detector is None or not self.detector.loaded or not self.detector_loaded:
            raise CopraDetectionUnavailable(self.detector_error or "The copra detector is not available.")
        return self.detector.check(self.features(batch))

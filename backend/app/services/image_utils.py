"""Image checks and preprocessing (Pillow + OpenCV), done on the server."""
import io

import cv2
import numpy as np
from PIL import Image, ImageOps, UnidentifiedImageError

MODEL_SIZE = 224  # MobileNetV2 input: 224 x 224 pixels

# Refuse absurdly large pictures (decompression-bomb protection). Pillow raises an error
# for images above twice this number of pixels.
Image.MAX_IMAGE_PIXELS = 40_000_000


class ImageProcessingError(Exception):
    """The bytes could not be read as a normal picture."""


def detect_image_type(data: bytes) -> tuple[str, str] | None:
    """Looks at the first bytes, so a renamed .txt file cannot pass as an image.

    Returns (mime type, file extension) or None.
    """
    if data[:3] == b"\xff\xd8\xff":
        return "image/jpeg", ".jpg"
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return "image/png", ".png"
    return None


def preprocess_image(data: bytes) -> np.ndarray:
    """Image bytes -> float32 array of shape (1, 224, 224, 3), RGB, pixel values 0-255.

    Pillow opens the file, fixes the phone's rotation (EXIF) and converts it to RGB.
    OpenCV then resizes it to 224 x 224 with non-antialiased bilinear interpolation.
    This is the same resize used by training (``tf.image.resize(..., antialias=False)``)
    and by ``train_copra_detector.py``. Pillow's antialiased BILINEAR filter produced
    visibly different pixels and made the model grade almost every photo as one class,
    so the resize must stay in step with training.
    The values stay 0-255 on purpose: the model itself rescales them to -1..1
    (see training/model_def.py), exactly as during training.
    """
    try:
        with Image.open(io.BytesIO(data)) as img:
            img.load()
            rgb = ImageOps.exif_transpose(img).convert("RGB")
            if rgb.width < 1 or rgb.height < 1:
                raise ImageProcessingError("Could not read this image.")
            resized = cv2.resize(
                np.asarray(rgb, dtype=np.uint8),
                (MODEL_SIZE, MODEL_SIZE),
                interpolation=cv2.INTER_LINEAR,
            )
            pixels = np.asarray(resized, dtype="float32")
    except (UnidentifiedImageError, OSError, ValueError, Image.DecompressionBombError) as exc:
        raise ImageProcessingError("Could not read this image.") from exc

    if pixels.ndim != 3 or pixels.shape[2] != 3:
        raise ImageProcessingError("Could not read this image.")
    return np.expand_dims(pixels, axis=0)


def encode_for_storage(data: bytes, max_side: int = 900, quality: int = 85) -> bytes:
    """Bytes -> a downscaled JPEG used for display and for the database copy.

    The model has already seen the full-resolution photo; this copy only needs to look
    good in the app and in the history list. Keeping it small (typically 100-200 KB)
    means the image can live in PostgreSQL on a free tier without filling the database.
    """
    with Image.open(io.BytesIO(data)) as img:
        img.load()
        rgb = ImageOps.exif_transpose(img).convert("RGB")
        rgb.thumbnail((max_side, max_side), Image.LANCZOS)
        buffer = io.BytesIO()
        rgb.save(buffer, format="JPEG", quality=quality, optimize=True)
        return buffer.getvalue()

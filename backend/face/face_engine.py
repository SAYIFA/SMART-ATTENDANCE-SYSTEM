"""
face/face_engine.py
===================
Thin re-export layer for the face recognition engine.

WHY THIS FILE EXISTS:
    views.py imports `from face.face_engine import get_face_embedding, verify_face`.
    The actual implementation lives in accounts/face_utils.py (MediaPipe-based).
    This file simply re-exports those functions so the import path works cleanly.

WHY MEDIAPIPE (not dlib):
    - dlib requires CMake + Visual Studio C++ Build Tools on Windows.
    - mediapipe installs via pip with zero native compilation.
    - MediaPipe Face Mesh gives 478 3D landmarks → 1434-dim vector,
      which is richer than dlib's 128-dim descriptor.

BACKWARD COMPATIBILITY:
    - Old dlib embeddings (length 128) are detected automatically.
    - verify_face() returns a clear error asking the student to re-register.
    - API contract (request format, response format, URLs) is unchanged.
    - Flutter frontend requires ZERO changes.
"""

# ── Re-export everything from the canonical implementation ──────────
from accounts.face_utils import (
    get_face_embedding,
    verify_face,
    check_image_quality,
    validate_gps,
)

__all__ = [
    'get_face_embedding',
    'verify_face',
    'check_image_quality',
    'validate_gps',
]

"""
accounts/face_utils.py
======================
Face detection and recognition using MediaPipe FaceLandmarker (Tasks API).

WHY MEDIAPIPE INSTEAD OF DLIB:
    - dlib requires CMake + Visual Studio C++ Build Tools on Windows.
    - MediaPipe installs via `pip install mediapipe` with zero compilation.
    - FaceLandmarker gives 478 3D landmarks → 1434-dim vector,
      which is richer than dlib's 128-dim descriptor.

BACKWARD COMPATIBILITY:
    - Old dlib embeddings (length == 128) are auto-detected in verify_face().
    - A clear error tells the student to re-register.
    - API contract (URLs, request/response format) is UNCHANGED.
    - Flutter frontend requires ZERO changes.

Functions:
    1. get_face_embedding(images)       — registration (multi-image)
    2. verify_face(stored, probe)       — attendance verification
    3. check_image_quality(image_bytes) — blur detection
    4. validate_gps(...)                — haversine geofencing

DEPENDENCIES:
    - mediapipe >= 0.10.20
    - numpy
    - opencv-python
"""

import math
import os
import io
import numpy as np
import cv2
from PIL import Image

# ─── MediaPipe Tasks API ─────────────────────────────────────────────
# MediaPipe >= 0.10.14 uses the Tasks API. The old mp.solutions.face_mesh
# is deprecated and removed in 0.10.32+.
from mediapipe.tasks.python import BaseOptions
from mediapipe.tasks.python.vision import (
    FaceLandmarker,
    FaceLandmarkerOptions,
    RunningMode,
)
import mediapipe as mp

# ─── CONSTANTS ───────────────────────────────────────────────────────
MIN_VALID_IMAGES = 15           # Increased to 15-25 for high accuracy as per user request

# MediaPipe FaceLandmarker produces 478 landmarks × 3 coords = 1434 floats.
MEDIAPIPE_EMBEDDING_SIZE = 478 * 3  # = 1434

# Old dlib/face_recognition produced 128-dim vectors.
# If we detect this size, the student must re-register.
DLIB_EMBEDDING_SIZE = 128

# Face match threshold as a PERCENTAGE (0-100).
# Euclidean distance is converted: match_pct = max(0, (1 - distance/2)) * 100
# 50% means distance <= 1.0 is accepted.
FACE_MATCH_THRESHOLD_PCT = 50

BLUR_THRESHOLD = 30.0           # Laplacian variance below this = blurry (lowered to allow slightly shaky captures)
EARTH_RADIUS_METERS = 6_371_000 # For GPS haversine

# ─── MODEL PATH ──────────────────────────────────────────────────────
# The .task model file is downloaded once and bundled with the project.
# It lives at: backend/face/face_landmarker.task
_MODEL_PATH = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    'face', 'face_landmarker.task'
)

# ─── HELPER: Create FaceLandmarker options ───────────────────────────

def _make_landmarker_options():
    """
    Build FaceLandmarkerOptions for IMAGE mode (single-frame processing).
    """
    return FaceLandmarkerOptions(
        base_options=BaseOptions(model_asset_path=_MODEL_PATH),
        running_mode=RunningMode.IMAGE,
        num_faces=1,                   # We expect exactly one face
        min_face_detection_confidence=0.5,
        min_face_presence_confidence=0.5,
        min_tracking_confidence=0.5,
        output_face_blendshapes=False, # Not needed for attendance
        output_facial_transformation_matrixes=False,
    )

# ─── HELPER: Extract landmarks from image bytes ─────────────────────

def extract_landmarks(image_bytes, landmarker):
    """
    Extract and normalize face landmarks from raw image bytes.

    Args:
        image_bytes: Raw image bytes (JPEG/PNG)
        landmarker:  An active FaceLandmarker instance

    Returns:
        tuple: (numpy_array_1d, error_string)
        - numpy_array_1d: Flattened normalized coordinates (1434 floats)
        - error_string: Error message if failed, else None
    """
    try:
        # 1. Decode image bytes → numpy array
        nparr = np.frombuffer(image_bytes, np.uint8)
        img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)
        if img is None:
            return None, "Could not decode image"

        # 2. Convert BGR → RGB (MediaPipe requires RGB)
        img_rgb = cv2.cvtColor(img, cv2.COLOR_BGR2RGB)

        # 3. Wrap in MediaPipe Image
        mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=img_rgb)

        # 4. Detect landmarks
        result = landmarker.detect(mp_image)

        if not result.face_landmarks:
            return None, "No face detected"

        if len(result.face_landmarks) > 1:
            return None, "Multiple faces detected. Ensure only one person is in frame."

        # 5. Extract 478 landmarks → (478, 3) array
        landmarks = result.face_landmarks[0]
        coords = np.array(
            [(lm.x, lm.y, lm.z) for lm in landmarks],
            dtype=np.float64
        )

        # 6. Normalize: center on centroid, scale to unit sphere
        #    This makes the vector invariant to position/scale in frame.
        centroid = np.mean(coords, axis=0)
        centered = coords - centroid

        max_dist = np.max(np.linalg.norm(centered, axis=1))
        if max_dist > 0:
            normalized = centered / max_dist
        else:
            normalized = centered

        # 7. Flatten to 1D (size = 1434)
        return normalized.flatten(), None

    except Exception as e:
        return None, f"Processing error: {str(e)}"


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 1. FACE REGISTRATION
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

def get_face_embedding(images):
    """
    Process a list of uploaded image files and compute an average face embedding.

    Args:
        images: list of uploaded image files (InMemoryUploadedFile or similar)

    Returns:
        tuple: (average_embedding, valid_count, errors)
        - average_embedding: np.ndarray (1434,) or None if not enough valid images
        - valid_count: int, number of images that produced valid embeddings
        - errors: list[str], per-image error/warning messages

    Signature is UNCHANGED from the dlib era — views.py calls it the same way.
    """
    embeddings = []
    errors = []

    # Create ONE landmarker instance, reuse for all images (faster).
    with FaceLandmarker.create_from_options(_make_landmarker_options()) as landmarker:

        for i, img_file in enumerate(images):
            img_index = i + 1
            try:
                # Read bytes
                img_bytes = img_file.read()
                img_file.seek(0)

                # Blur check (anti-spoofing)
                is_blurry, blur_score = check_image_quality(img_bytes)
                if is_blurry:
                    errors.append(
                        f"Image {img_index}: Too blurry (score={blur_score:.1f}, "
                        f"min={BLUR_THRESHOLD}). Use a clearer image."
                    )
                    continue

                # Extract landmark-based embedding
                embedding, error_msg = extract_landmarks(img_bytes, landmarker)
                if embedding is None:
                    errors.append(f"Image {img_index}: {error_msg}")
                    continue

                embeddings.append(embedding)

            except Exception as e:
                errors.append(f"Image {img_index}: Critical error - {str(e)}")
                continue

    valid_count = len(embeddings)
    if valid_count < MIN_VALID_IMAGES:
        return None, valid_count, errors

    # NO LONGER AVERAGING. We store ALL valid embeddings as a flat blob.
    # This allows comparing against multiple specific angles (robustness)
    # We limit to top 25 if more were uploaded
    final_embeddings = embeddings[:25]
    embedding_blob = np.array(final_embeddings, dtype=np.float64).tobytes()
    
    return embedding_blob, len(final_embeddings), errors


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 2. FACE VERIFICATION (for attendance)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

def verify_face(stored_embedding_bytes, probe_image_file):
    """
    Compare a stored face embedding against a new probe image.

    Args:
        stored_embedding_bytes: bytes from StudentProfile.face_embedding
        probe_image_file: uploaded image file (single image)

    Returns:
        dict with keys:
          - match (bool): True if face matches
          - distance (float): Euclidean distance (lower = more similar)
          - threshold (float): The threshold used
          - error (str or None): Error message if something went wrong

    Signature and return format are UNCHANGED — Flutter sees no difference.
    """
    try:
        if not stored_embedding_bytes:
            return {
                'match': False, 'distance': None,
                'match_percentage': 0,
                'threshold': FACE_MATCH_THRESHOLD_PCT,
                'error': 'No registered face found.'
            }

        # Deserialize stored embeddings
        # The blob contains N embeddings of size 1434 each.
        full_data = np.frombuffer(stored_embedding_bytes, dtype=np.float64)
        
        # ── BACKWARD COMPAT: detect old/single embeddings ──
        if full_data.shape[0] == DLIB_EMBEDDING_SIZE:
             return {
                'match': False, 'distance': None,
                'threshold': FACE_MATCH_THRESHOLD_PCT,
                'error': 'Old face data detected. Please re-register.'
            }
        
        # Determine how many embeddings we have
        num_embeddings = full_data.shape[0] // MEDIAPIPE_EMBEDDING_SIZE
        if num_embeddings == 0:
            return {'match': False, 'error': 'Corrupt face data. Re-register.'}
            
        # Reshape to (N, 1434)
        stored_vectors = full_data.reshape((num_embeddings, MEDIAPIPE_EMBEDDING_SIZE))

        # Read probe image
        img_bytes = probe_image_file.read()
        probe_image_file.seek(0)

        # Anti-spoofing: blur check
        is_blurry, blur_score = check_image_quality(img_bytes)
        if is_blurry:
            return {
                'match': False, 'distance': None,
                'threshold': FACE_MATCH_THRESHOLD_PCT,
                'error': f'Image too blurry (score={blur_score:.1f}). Take a clearer photo.'
            }

        # Extract embedding from probe image
        with FaceLandmarker.create_from_options(_make_landmarker_options()) as landmarker:
            probe_embedding, error_msg = extract_landmarks(img_bytes, landmarker)

        if probe_embedding is None:
            return {
                'match': False, 'distance': None,
                'threshold': FACE_MATCH_THRESHOLD_PCT,
                'error': error_msg
            }

        # ── BEST MATCH ALGORITHM ──
        # Compare probe against ALL stored reference vectors
        distances = np.linalg.norm(stored_vectors - probe_embedding, axis=1)
        best_distance = float(np.min(distances))
        
        # Convert to percentage
        match_percentage = max(0.0, (1 - best_distance / 2)) * 100
        match_percentage = round(match_percentage, 1)
        is_match = match_percentage >= FACE_MATCH_THRESHOLD_PCT

        return {
            'match': is_match,
            'distance': best_distance,
            'match_percentage': match_percentage,
            'threshold': FACE_MATCH_THRESHOLD_PCT,
            'samples_checked': num_embeddings,
            'error': None
        }
    except Exception as e:
        return {
            'match': False, 'distance': None,
            'threshold': FACE_MATCH_THRESHOLD_PCT,
            'error': f'Verification error: {str(e)}'
        }


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 3. IMAGE QUALITY CHECK
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

def check_image_quality(image_bytes):
    """
    Check if an image is blurry using variance of Laplacian.

    Args:
        image_bytes: Raw image bytes

    Returns:
        tuple: (is_blurry: bool, blur_score: float)
        - is_blurry: True if score < BLUR_THRESHOLD
        - blur_score: The Laplacian variance (higher = sharper)
    """
    nparr = np.frombuffer(image_bytes, np.uint8)
    img = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

    if img is None:
        return True, 0.0

    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    score = cv2.Laplacian(gray, cv2.CV_64F).var()

    return score < BLUR_THRESHOLD, round(score, 2)


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 4. GPS GEOFENCING
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

def validate_gps(student_lat, student_lng, class_lat, class_lng, radius_m):
    """
    Haversine distance check between student and classroom coordinates.

    Args:
        student_lat, student_lng: Student's GPS coordinates
        class_lat, class_lng: Classroom's GPS coordinates
        radius_m: Allowed radius in meters

    Returns:
        dict with keys:
          - within_radius (bool)
          - distance_m (float): actual distance in meters
          - allowed_radius_m (float)
    """
    try:
        lat1 = math.radians(float(student_lat))
        lon1 = math.radians(float(student_lng))
        lat2 = math.radians(float(class_lat))
        lon2 = math.radians(float(class_lng))

        dlat = lat2 - lat1
        dlon = lon2 - lon1

        a = (math.sin(dlat / 2) ** 2 +
             math.cos(lat1) * math.cos(lat2) * math.sin(dlon / 2) ** 2)
        c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))
        distance = EARTH_RADIUS_METERS * c

        return {
            'within_radius': distance <= radius_m,
            'distance_m': round(distance, 2),
            'allowed_radius_m': radius_m
        }
    except Exception:
        return {
            'within_radius': False,
            'distance_m': -1,
            'allowed_radius_m': radius_m
        }

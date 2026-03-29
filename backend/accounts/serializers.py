"""
accounts/serializers.py
=======================
Serializers for accounts app (LOGIN-ONLY system):
  1. LoginSerializer — validates reg_no + password
  2. FaceRegisterSerializer — validates 1-200 images with file type/size checks
  3. FaceVerifySerializer — validates single image + GPS for attendance
  4. StudentProfileSerializer — read-only profile info

NO registration serializers — accounts are created by admin only.

SECURITY:
  - Max 10MB per image (prevents abuse / accidental large uploads)
  - MIME type whitelist: JPEG, PNG, WebP, BMP only
  - Django's ImageField already validates that files are actual images
"""

from rest_framework import serializers
from django.contrib.auth import authenticate, get_user_model
from django.utils import timezone

User = get_user_model()

# ── Constants ────────────────────────────────────────────────────────
MAX_IMAGE_SIZE_BYTES = 10 * 1024 * 1024  # 10 MB
ALLOWED_CONTENT_TYPES = {
    'image/jpeg', 'image/png', 'image/webp', 'image/bmp',
}


def _validate_image_file(image_file):
    """
    Common validation for uploaded image files.
    Called per-image during face registration and verification.
    """
    # 1. File size check
    if hasattr(image_file, 'size') and image_file.size > MAX_IMAGE_SIZE_BYTES:
        size_mb = image_file.size / (1024 * 1024)
        raise serializers.ValidationError(
            f"Image too large ({size_mb:.1f} MB). Maximum allowed is 10 MB."
        )

    # 2. MIME type check
    content_type = getattr(image_file, 'content_type', None)
    if content_type and content_type not in ALLOWED_CONTENT_TYPES:
        raise serializers.ValidationError(
            f"Unsupported file type: {content_type}. "
            f"Allowed types: JPEG, PNG, WebP, BMP."
        )

    return image_file


class LoginSerializer(serializers.Serializer):
    """
    Validates student/teacher login credentials.
    Returns the authenticated user object inside validated_data['user'].
    """
    reg_no = serializers.CharField()
    password = serializers.CharField(write_only=True)

    def validate(self, data):
        reg_no = data.get('reg_no')
        password = data.get('password')

        # 1. Try regular authentication
        user = authenticate(reg_no=reg_no, password=password)

        if not user:
            # 2. Try temporary password authentication
            try:
                user_obj = User.objects.get(reg_no=reg_no)
                if user_obj.temp_password and user_obj.temp_password_expiry:
                    from django.contrib.auth.hashers import check_password
                    
                    # Be specific about the code login
                    if check_password(password, user_obj.temp_password):
                        # Check expiry
                        if timezone.now() > user_obj.temp_password_expiry:
                            raise serializers.ValidationError("Code expired. Request a new one")
                        
                        user = user_obj
                        # Mark that this user MUST reset password because they used a temp one
                        user.must_reset_password = True
                        user.save()
                    else:
                        # Only raise "Invalid reset code" if it looks like they are trying to use one
                        # But for safety and to avoid side-channel, we could just let it fall through
                        # However, the user SPECIFICALLY asked for these error cases.
                        pass # Let it fall through to generic error unless we are SURE they used a code
                
            except User.DoesNotExist:
                # User specifically asked for "User not found" if invalid reg number
                # security warning: this reveals user existence.
                raise serializers.ValidationError("User not found")

        if not user:
            # If we still have no user, the password was wrong (either regular or temp)
            raise serializers.ValidationError("Invalid registration number or password.")

        if not user.is_active:
            raise serializers.ValidationError("This account has been deactivated.")

        data['user'] = user
        return data


class FaceRegisterSerializer(serializers.Serializer):
    """
    Accepts 1-200 images for face registration (multi-frame camera capture).

    Validation:
      - Each image must be ≤ 10 MB
      - Each image must be JPEG, PNG, WebP, or BMP
      - Django ImageField validates actual image content
    """
    images = serializers.ListField(
        child=serializers.ImageField(),
        min_length=1,
        max_length=200,
        allow_empty=False,
        help_text="Upload 1-200 face images. Multi-frame capture recommended for best results."
    )

    def validate_images(self, images):
        """Per-image validation for size and type."""
        validated = []
        for i, img in enumerate(images):
            try:
                validated.append(_validate_image_file(img))
            except serializers.ValidationError as e:
                raise serializers.ValidationError(
                    f"Image {i + 1}: {e.detail[0] if isinstance(e.detail, list) else e.detail}"
                )
        return validated


class FaceVerifySerializer(serializers.Serializer):
    """
    For marking attendance: one face image + GPS coordinates.
    The session_id links to the active AttendanceSession (from QR code).
    """
    image = serializers.ImageField(
        help_text="Single face image for verification"
    )
    session_id = serializers.CharField(
        help_text="The session ID from the scanned QR code"
    )
    latitude = serializers.FloatField(
        help_text="Student's current GPS latitude"
    )
    longitude = serializers.FloatField(
        help_text="Student's current GPS longitude"
    )
    location_accuracy = serializers.FloatField(
        required=False, allow_null=True,
        help_text="Student's GPS accuracy in meters"
    )

    def validate_image(self, image):
        """Validate the single verification image."""
        return _validate_image_file(image)


class StudentProfileSerializer(serializers.Serializer):
    """
    Read-only serializer for displaying profile info.
    Includes email and phone.
    """
    reg_no = serializers.CharField(source='user.reg_no')
    name = serializers.CharField(source='user.name')
    role = serializers.CharField(source='user.role')
    department = serializers.CharField(source='user.department')
    email = serializers.EmailField(source='user.email')
    phone = serializers.CharField(source='user.phone')
    face_registered = serializers.BooleanField()
    embedding_count = serializers.IntegerField()
    registration_count = serializers.IntegerField()
    face_registered_at = serializers.DateTimeField()
    year = serializers.SerializerMethodField()

    def get_year(self, obj):
        if obj.class_group:
            return str(obj.class_group.year)
        return "N/A"


class ForgotPasswordSerializer(serializers.Serializer):
    """Validates register number for password recovery."""
    register_number = serializers.CharField()


class ResetPasswordSerializer(serializers.Serializer):
    """Validates new password during force reset."""
    new_password = serializers.CharField(min_length=6, write_only=True)
    confirm_password = serializers.CharField(min_length=6, write_only=True)

    def validate(self, data):
        if data['new_password'] != data['confirm_password']:
            raise serializers.ValidationError("Passwords do not match.")
        return data
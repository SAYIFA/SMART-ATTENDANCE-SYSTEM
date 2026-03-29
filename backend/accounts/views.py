"""
accounts/views.py
=================
API Views (LOGIN-ONLY system — NO self-registration):
  1. LoginView — POST reg_no + password → JWT tokens + must_change_password flag
  2. LogoutView — POST refresh token → blacklists token, invalidates session
  3. ChangePasswordView — POST old + new password → updates password, clears flag
  4. FaceRegisterView — POST 20-30 images → store average embedding (JWT required)
  5. FaceVerifyView — POST image + GPS + session_id → mark attendance (JWT required)
  6. StudentProfileView — GET current student's profile (JWT required)

SYSTEM POLICY:
  - Only Django superuser creates accounts via admin panel.
  - No self-registration endpoints exist.
  - First login forces password change.
"""
# ── Face engine (MediaPipe-based, no dlib/CMake required) ──
from .face_utils import get_face_embedding, verify_face, validate_gps

from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework import status
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.parsers import MultiPartParser, FormParser
from rest_framework_simplejwt.tokens import RefreshToken

from django.utils import timezone
from django.contrib.auth import get_user_model, authenticate
from django.contrib.auth.hashers import make_password
from django.core.mail import send_mail
from django.conf import settings

from .models import StudentProfile
from .serializers import (
    LoginSerializer,
    FaceRegisterSerializer,
    FaceVerifySerializer,
    StudentProfileSerializer,
    ForgotPasswordSerializer,
    ResetPasswordSerializer,
)

User = get_user_model()


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 1. LOGIN
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━


class LogoutView(APIView):
    """
    POST /api/accounts/logout/

    Headers:
        Authorization: Bearer <access_token>

    Body (JSON):
        { "refresh": "<refresh_token>" }

    Returns:
        200: { "message": "Logged out successfully." }
        400: { "error": "Refresh token is required." }
    """
    permission_classes = [IsAuthenticated]

    def post(self, request):
        refresh_token = request.data.get('refresh')
        if not refresh_token:
            return Response(
                {'error': 'Refresh token is required.'},
                status=status.HTTP_400_BAD_REQUEST
            )
        try:
            token = RefreshToken(refresh_token)
            token.blacklist()
            return Response(
                {'message': 'Logged out successfully.'},
                status=status.HTTP_200_OK
            )
        except Exception:
            return Response(
                {'error': 'Invalid or expired token.'},
                status=status.HTTP_400_BAD_REQUEST
            )

class LoginView(APIView):
    """
    POST /api/accounts/login/

    Body (JSON):
        { "reg_no": "STU001", "password": "mypassword" }

    Returns:
        {
            "access": "...",
            "refresh": "...",
            "role": "student",
            "reg_no": "STU001",
            "name": "John",
            "must_change_password": true/false
        }
    """
    permission_classes = [AllowAny]

    def post(self, request):
        serializer = LoginSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        user = serializer.validated_data['user']
        refresh = RefreshToken.for_user(user)

        # Check face registration status for students
        face_registered = False
        if user.role == 'student':
            try:
                face_registered = user.student_profile.face_registered
            except StudentProfile.DoesNotExist:
                # Create profile if missing (should not happen in normal flow)
                StudentProfile.objects.get_or_create(user=user)
                face_registered = False

        return Response({
            'access': str(refresh.access_token),
            'refresh': str(refresh),
            'role': user.role,
            'reg_no': user.reg_no,
            'name': user.name,
            'email': user.email,
            'phone': user.phone,
            'face_registered': face_registered,
            'must_change_password': user.must_change_password,
            'must_reset_password': user.must_reset_password,
        }, status=status.HTTP_200_OK)


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 2. CHANGE PASSWORD (first-login enforcement)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class ChangePasswordView(APIView):
    """
    POST /api/accounts/change-password/
    Used for first-login password change enforcement.
    """
    permission_classes = [IsAuthenticated]

    def post(self, request):
        old_password = request.data.get('old_password', '')
        new_password = request.data.get('new_password', '')

        if not old_password or not new_password:
            return Response(
                {"error": "Both old_password and new_password are required."},
                status=status.HTTP_400_BAD_REQUEST
            )

        if len(new_password) < 6:
            return Response(
                {"error": "New password must be at least 6 characters."},
                status=status.HTTP_400_BAD_REQUEST
            )

        user = request.user

        if not user.check_password(old_password):
            return Response(
                {"error": "Current password is incorrect."},
                status=status.HTTP_400_BAD_REQUEST
            )

        user.set_password(new_password)
        user.must_change_password = False
        user.save()

        return Response(
            {"message": "Password changed successfully."},
            status=status.HTTP_200_OK
        )


class ForgotPasswordView(APIView):
    """
    POST /api/accounts/forgot-password/
    Generates a 6-digit temporary password and sends it via email.
    """
    permission_classes = [AllowAny]

    def post(self, request):
        serializer = ForgotPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        register_number = serializer.validated_data['register_number']
        
        try:
            # Step 1: Find user by register_number
            user = User.objects.filter(reg_no=register_number).first()

            if not user:
                return Response(
                    {"error": "User not found. Please check your Register Number."},
                    status=status.HTTP_404_NOT_FOUND
                )

            # Step 2: Check if email exists
            if not user.email:
                return Response(
                    {"error": "No email registered for this account. Please contact your admin."},
                    status=status.HTTP_400_BAD_REQUEST
                )

            # Generate 6-char Alphanumeric OTP
            import random
            import string
            otp = "".join(random.choices(string.ascii_uppercase + string.digits, k=6))
            
            # Hash and save
            user.temp_password = make_password(otp)
            user.temp_password_expiry = timezone.now() + timezone.timedelta(minutes=10)
            user.must_reset_password = False 
            user.save()

            # Send email (mandatory)
            try:
                subject = "Your Temporary Password - Smart Attendance"
                message = (
                    f"Hello {user.name},\n\n"
                    f"Your temporary login code is: {otp}\n\n"
                    f"This code will expire in 10 minutes.\n"
                    f"Use it to log in and reset your password immediately."
                )
                send_mail(
                    subject,
                    message,
                    settings.DEFAULT_FROM_EMAIL,
                    [user.email],
                    fail_silently=False,
                )
            except Exception as e:
                print(f"EMAIL SEND FAILED: {e}")
                return Response(
                    {"error": "Failed to send email. Please try again later."},
                    status=status.HTTP_500_INTERNAL_SERVER_ERROR
                )

            masked_email = user.email[:3] + "***" + user.email[user.email.index('@'):]
            return Response(
                {
                    "message": f"A temporary code has been sent to {masked_email}. Check your inbox.",
                },
                status=status.HTTP_200_OK
            )

        except Exception as e:
            return Response(
                {"error": str(e)},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )


class ResetPasswordView(APIView):
    """
    POST /api/accounts/reset-password/
    Forced password reset after logging in with a temporary password.
    """
    permission_classes = [IsAuthenticated]

    def post(self, request):
        user = request.user
        
        # Security check: Only allow if must_reset_password is True
        if not user.must_reset_password:
            return Response(
                {"error": "You do not have permission to reset your password at this time."},
                status=status.HTTP_403_FORBIDDEN
            )

        serializer = ResetPasswordSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        new_password = serializer.validated_data['new_password']
        
        # Update password
        user.set_password(new_password)
        user.temp_password = None
        user.temp_password_expiry = None
        user.must_reset_password = False
        user.must_change_password = False # Also clear first-login flag if it was set
        user.save()

        return Response(
            {"message": "Password reset successfully. You can now access your dashboard."},
            status=status.HTTP_200_OK
        )


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 3. FACE REGISTRATION
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class FaceRegisterView(APIView):
    """
    POST /api/accounts/student/face/register/

    Headers:
        Authorization: Bearer <access_token>

    Body (multipart/form-data):
        images: [file1, file2, ..., file20-30]

    Returns:
        201: { "message": "...", "valid_images": 25, "total_uploaded": 30, "warnings": [...] }
        400: { "error": "...", "details": [...] }
    """
    permission_classes = [IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        # ── Step 1: Ensure user is a student ──
        if request.user.role != 'student':
            return Response(
                {"error": "Only students can register their face."},
                status=status.HTTP_403_FORBIDDEN
            )

        # ── Step 2: Validate images ──
        serializer = FaceRegisterSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        images = serializer.validated_data['images']

        # ── Step 3: Get or create StudentProfile ──
        profile, _ = StudentProfile.objects.get_or_create(user=request.user)

        # ── Step 4: Check Registration Attempt Limit (Max 3) ──
        MAX_ATTEMPTS = 3
        if profile.registration_count >= MAX_ATTEMPTS:
            return Response(
                {"error": f"You have reached the maximum number of face registration attempts ({MAX_ATTEMPTS}/3). Please contact Admin to reset."},
                status=status.HTTP_403_FORBIDDEN
            )

        # Re-registration is ALLOWED. We simply overwrite the old data.
        is_re_registration = profile.face_registered

        # ── Step 4: Process images → embedding ──
        embedding, valid_count, errors = get_face_embedding(images)

        if embedding is None:
            return Response({
                "error": f"Face not detected clearly. Only {valid_count} valid images found. "
                         f"Please try again in better lighting.",
                "valid_images": valid_count,
                "total_uploaded": len(images),
                "details": errors,
            }, status=status.HTTP_400_BAD_REQUEST)

        # ── Step 6: Store embedding blob and increment count ──
        # Note: get_face_embedding now returns a serialized bytes blob
        profile.face_embedding = embedding
        profile.face_registered = True
        profile.embedding_count = valid_count
        profile.face_registered_at = timezone.now()
        profile.registration_count += 1
        profile.save()

        attempts_left = MAX_ATTEMPTS - profile.registration_count

        msg = "Face re-registered successfully! 🔄" if is_re_registration else "Face registered successfully! ✅"
        return Response({
            "message": msg,
            "valid_images": valid_count,
            "total_uploaded": len(images),
            "attempts_used": profile.registration_count,
            "attempts_left": attempts_left,
            "warnings": errors if errors else None,
        }, status=status.HTTP_201_CREATED)

    def delete(self, request):
        """
        DELETE /api/accounts/student/face/register/
        Clears the face data for the current student.
        """
        if request.user.role != 'student':
            return Response({"error": "Unauthorized"}, status=status.HTTP_403_FORBIDDEN)
            
        try:
            profile = StudentProfile.objects.get(user=request.user)
            profile.face_embedding = None
            profile.face_registered = False
            profile.embedding_count = 0
            profile.save()
            return Response({"message": "Face data cleared successfully."}, status=status.HTTP_200_OK)
        except StudentProfile.DoesNotExist:
            return Response({"error": "Profile not found"}, status=status.HTTP_404_NOT_FOUND)


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 4. FACE VERIFICATION (for attendance)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class FaceVerifyView(APIView):
    """
    POST /api/accounts/student/face/verify/

    Headers:
        Authorization: Bearer <access_token>

    Body (multipart/form-data):
        image: <face_photo>
        session_id: "abc-123-session"
        latitude: 12.9716
        longitude: 77.5946
    """
    permission_classes = [IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request):
        # ── Step 1: Ensure user is a student ──
        if request.user.role != 'student':
            return Response(
                {"error": "Only students can verify attendance."},
                status=status.HTTP_403_FORBIDDEN
            )

        # ── Step 2: Validate input ──
        serializer = FaceVerifySerializer(data=request.data)
        serializer.is_valid(raise_exception=True)

        image = serializer.validated_data['image']
        session_id = serializer.validated_data['session_id']
        student_lat = serializer.validated_data['latitude']
        student_lng = serializer.validated_data['longitude']

        # ── Step 3: Get student profile ──
        try:
            profile = StudentProfile.objects.get(user=request.user)
        except StudentProfile.DoesNotExist:
            return Response(
                {"error": "Student profile not found. Please contact admin."},
                status=status.HTTP_404_NOT_FOUND
            )

        if not profile.face_registered or not profile.face_embedding:
            return Response(
                {"error": "Face not registered. Please register your face first."},
                status=status.HTTP_400_BAD_REQUEST
            )

        # ── Step 4: Validate attendance session ──
        from core.models import AttendanceSession, AttendanceRecord
        try:
            session = AttendanceSession.objects.get(
                session_id=session_id,
                status='open'
            )
        except AttendanceSession.DoesNotExist:
            return Response(
                {"error": "Invalid or expired session. Ask your teacher to generate a new QR code."},
                status=status.HTTP_404_NOT_FOUND
            )

        # ── Step 5: Check if already marked ──
        already_marked = AttendanceRecord.objects.filter(
            student=profile,
            session=session
        ).exists()

        if already_marked:
            return Response(
                {"error": "Attendance already marked for this session."},
                status=status.HTTP_409_CONFLICT
            )

        # ── Step 6: GPS Geofencing (Dynamic Radius with 50m Limit) ──
        if session.teacher_latitude is not None and session.teacher_longitude is not None:
            # Formula: 5m base + teacher tolerance + student tolerance
            BASE_RADIUS_M = 5.0
            student_accuracy = float(request.data.get('location_accuracy', 0) or 0)
            teacher_accuracy = float(session.teacher_location_accuracy or 0)

            # Capped at 50m maximum for security
            ALLOWED_RADIUS_M = min(BASE_RADIUS_M + teacher_accuracy + student_accuracy, 50.0)

            gps_result = validate_gps(
                student_lat, student_lng,
                session.teacher_latitude, session.teacher_longitude,
                ALLOWED_RADIUS_M
            )

            # Debug logging for monitoring
            print(f"DEBUG GPS: Student Acc:{student_accuracy}m, Teacher Acc:{teacher_accuracy}m")
            print(f"DEBUG GPS: Distance:{gps_result['distance_m']}m, Allowed:{ALLOWED_RADIUS_M}m")

            if not gps_result['within_radius']:
                return Response({
                    "error": "You are not within the allowed location range",
                    "distance": gps_result['distance_m'],
                    "allowed_radius": ALLOWED_RADIUS_M,
                    "gps_details": gps_result,
                }, status=status.HTTP_403_FORBIDDEN)
        else:
            return Response({
                "error": "Teacher location not available. Try again.",
            }, status=status.HTTP_403_FORBIDDEN)

        # ── Step 7: Face Verification ──
        face_result = verify_face(profile.face_embedding, image)

        if face_result['error']:
            return Response({
                "error": face_result['error'],
                "face_details": face_result,
            }, status=status.HTTP_400_BAD_REQUEST)

        if not face_result['match']:
            return Response({
                "error": f"Face recognition confidence too low ({face_result['match_percentage']}%). Please try again.",
                "match_percentage": face_result['match_percentage'],
                "face_details": face_result,
            }, status=status.HTTP_403_FORBIDDEN)

        # ── Step 8: Mark Attendance ──
        AttendanceRecord.objects.create(
            student=profile,
            session=session,
            status='PRESENT',
            gps_verified=gps_result['within_radius'],
            face_verified=True,
        )

        return Response({
            "message": f"Face recognized ({face_result['match_percentage']}% match). Attendance marked successfully!",
            "face_match": True,
            "match_percentage": face_result['match_percentage'],
            "face_distance": face_result['distance'],
            "gps_valid": gps_result['within_radius'],
            "gps_distance_m": gps_result['distance_m'],
            "session_id": session_id,
        }, status=status.HTTP_200_OK)


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 5. STUDENT PROFILE (read-only)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

class StudentProfileView(APIView):
    """
    GET /api/accounts/student/profile/
    Returns student profile with face registration status, email, and phone.
    """
    permission_classes = [IsAuthenticated]

    def get(self, request):
        if request.user.role != 'student':
            return Response(
                {"error": "Only students have student profiles."},
                status=status.HTTP_403_FORBIDDEN
            )

        profile, _ = StudentProfile.objects.get_or_create(user=request.user)
        serializer = StudentProfileSerializer(profile)

        return Response(serializer.data, status=status.HTTP_200_OK)


class UserProfileView(APIView):
    """
    GET /api/accounts/profile/
    Returns general user profile (suitable for teachers).
    """
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response({
            "reg_no": user.reg_no,
            "name": user.name,
            "role": user.role,
            "department": user.department,
            "email": user.email,
            "phone": user.phone,
        }, status=status.HTTP_200_OK)


class ProfileUpdateView(APIView):
    """
    POST /api/accounts/profile/update/
    Updates email and phone for the current user.
    """
    permission_classes = [IsAuthenticated]

    def post(self, request):
        email = request.data.get('email')
        phone = request.data.get('phone')

        if not email or not phone:
            return Response(
                {"error": "Both email and phone number are mandatory."},
                status=status.HTTP_400_BAD_REQUEST
            )

        user = request.user
        
        # Check for uniqueness
        if User.objects.filter(email=email).exclude(id=user.id).exists():
            return Response({"error": "This email is already in use."}, status=status.HTTP_400_BAD_REQUEST)
        if User.objects.filter(phone=phone).exclude(id=user.id).exists():
            return Response({"error": "This phone number is already in use."}, status=status.HTTP_400_BAD_REQUEST)

        user.email = email
        user.phone = phone
        user.save()

        return Response({
            "message": "Profile updated successfully.",
            "email": user.email,
            "phone": user.phone
        }, status=status.HTTP_200_OK)

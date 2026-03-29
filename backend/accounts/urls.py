"""
accounts/urls.py
================
URL routing for accounts app.
All endpoints are prefixed with /api/accounts/ (set in smart_attendance/urls.py).

SYSTEM POLICY: No registration endpoints. Only login + logout + password change.
"""

from django.urls import path
from rest_framework_simplejwt.views import TokenRefreshView

from .views import (
    LoginView,
    LogoutView,
    ChangePasswordView,
    FaceRegisterView,
    FaceVerifyView,
    StudentProfileView,
    ForgotPasswordView,
    ResetPasswordView,
    UserProfileView,
    ProfileUpdateView,
)

urlpatterns = [
    # ── Auth (login-only, no registration) ──
    path('login/', LoginView.as_view(), name='login'),
    path('logout/', LogoutView.as_view(), name='logout'),
    path('token/refresh/', TokenRefreshView.as_view(), name='token_refresh'),
    path('change-password/', ChangePasswordView.as_view(), name='change-password'),
    path('forgot-password/', ForgotPasswordView.as_view(), name='forgot-password'),
    path('reset-password/', ResetPasswordView.as_view(), name='reset-password'),

    # ── General Profile ──
    path('profile/', UserProfileView.as_view(), name='profile'),
    path('profile/update/', ProfileUpdateView.as_view(), name='profile-update'),

    # ── Student Profile ──
    path('student/profile/', StudentProfileView.as_view(), name='student-profile'),

    # ── Face Registration (JWT required, student only) ──
    path('student/face/register/', FaceRegisterView.as_view(), name='face-register'),

    # ── Face Verification / Attendance (JWT required, student only) ──
    path('student/face/verify/', FaceVerifyView.as_view(), name='face-verify'),
]
"""
accounts/models.py
==================
Custom User model (login via reg_no) and StudentProfile (face embeddings).

SYSTEM POLICY:
- ONLY Django superuser (admin panel) creates users.
- NO self-registration from frontend.
- First login forces password change via must_change_password flag.
"""

from django.contrib.auth.models import AbstractBaseUser, PermissionsMixin
from django.db import models
from django.utils import timezone
from .manager import UserManager


class User(AbstractBaseUser, PermissionsMixin):
    """
    Custom user model.
    - Students log in with reg_no + password.
    - Teachers/Admins also use reg_no.
    """
    ROLE_CHOICES = (
        ('admin', 'Admin'),
        ('teacher', 'Teacher'),
        ('student', 'Student'),
    )

    reg_no = models.CharField(max_length=20, unique=True)
    name = models.CharField(max_length=100, blank=True, default='')
    role = models.CharField(max_length=10, choices=ROLE_CHOICES)
    department = models.CharField(max_length=50, blank=True)
    
    # NEW fields for Enhanced Profile & Security
    email = models.EmailField(unique=True, null=True, blank=True)
    phone = models.CharField(max_length=15, unique=True, null=True, blank=True)
    
    # Temporary password for "Forgot Password" flow
    temp_password = models.CharField(max_length=128, null=True, blank=True)
    temp_password_expiry = models.DateTimeField(null=True, blank=True)
    must_reset_password = models.BooleanField(default=False)

    # First-login password change enforcement
    must_change_password = models.BooleanField(
        default=True,
        help_text='Forces password change on first login. '
                  'Automatically set to False after user changes password.'
    )

    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)
    date_joined = models.DateTimeField(default=timezone.now)

    USERNAME_FIELD = 'reg_no'
    REQUIRED_FIELDS = ['role']

    objects = UserManager()

    def __str__(self):
        return f"{self.reg_no} ({self.role})"


class StudentProfile(models.Model):
    """
    One-to-one with User (only for students).
    Stores the AVERAGE face embedding as raw bytes (128-dim float64 numpy array).
    We do NOT store images — only the mathematical encoding.
    """
    user = models.OneToOneField(
        User,
        on_delete=models.CASCADE,
        related_name='student_profile'
    )

    # Link to class/section (optional, can be set by admin)
    class_group = models.ForeignKey(
        'core.Class',
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='students'
    )

    # Face embedding stored as binary (numpy .tobytes())
    face_embedding = models.BinaryField(null=True, blank=True)

    # Has the student completed face registration?
    face_registered = models.BooleanField(default=False)

    # How many valid images were used to compute the embedding
    embedding_count = models.IntegerField(default=0)

    # How many times the student has attempted registration/re-registration
    registration_count = models.IntegerField(default=0)

    # When face was registered
    face_registered_at = models.DateTimeField(null=True, blank=True)

    def __str__(self):
        status = "✅ Registered" if self.face_registered else "❌ Not Registered"
        return f"{self.user.reg_no} — Face {status}"
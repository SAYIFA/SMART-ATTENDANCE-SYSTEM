"""
accounts/signals.py
===================
Auto-create a StudentProfile whenever a NEW user with role='student' is saved.

WHY:
- Without this, when a student registers, they'd have no StudentProfile.
- The face registration endpoint needs a profile to exist.
- We use get_or_create as a safety net (idempotent).
- We ONLY create profiles for students, not admins or teachers.
"""

from django.db.models.signals import post_save
from django.dispatch import receiver
from django.conf import settings


@receiver(post_save, sender=settings.AUTH_USER_MODEL)
def create_student_profile(sender, instance, created, **kwargs):
    """
    Fires after any User is saved.
    If the user is new AND their role is 'student', create a StudentProfile.
    """
    if created and instance.role == 'student':
        from .models import StudentProfile  # Late import to avoid circular imports
        StudentProfile.objects.get_or_create(user=instance)

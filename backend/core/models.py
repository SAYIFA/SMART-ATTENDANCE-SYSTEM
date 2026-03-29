"""
core/models.py
==============
Refactored schema:
  - Department, Subject, Class (structural)
  - Timetable (individual teacher-class-subject slots — created by Teachers)
  - AttendanceSession (linked to Timetable)
  - AttendanceRecord (student attendance per session)
"""

from django.db import models
from django.contrib.auth.models import AbstractUser, BaseUserManager
from django.utils.translation import gettext_lazy as _
from django.core.validators import MinValueValidator, MaxValueValidator
from django.conf import settings


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# DEPARTMENT
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class Department(models.Model):
    name = models.CharField(max_length=100, unique=True)
    code = models.CharField(max_length=20, unique=True)

    def __str__(self):
        return self.name


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# SUBJECT
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class Subject(models.Model):
    """Academic subject (e.g. 'Data Structures', code='CS201')."""
    name = models.CharField(max_length=100)
    code = models.CharField(max_length=20, unique=True)

    class Meta:
        ordering = ['name']

    def __str__(self):
        return f"{self.name} ({self.code})"


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# CLASS
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class Class(models.Model):
    class ProgramType(models.TextChoices):
        UG = 'UG', _('Undergraduate')
        PG = 'PG', _('Postgraduate')

    department = models.ForeignKey(Department, on_delete=models.CASCADE)
    program = models.CharField(max_length=5, choices=ProgramType.choices)
    year = models.IntegerField()          # 1, 2, 3, 4
    section = models.CharField(max_length=10)  # A, B, C
    semester = models.IntegerField()      # Current semester
    start_year = models.IntegerField(null=True, blank=True)
    end_year = models.IntegerField(null=True, blank=True)

    class Meta:
        unique_together = ('department', 'program', 'year', 'section')
        verbose_name_plural = 'Classes'

    def __str__(self):
        years = f" ({self.start_year}-{self.end_year})" if self.start_year and self.end_year else ""
        return f"{self.program} - Year {self.year} - {self.section} ({self.department.code}){years}"


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# TIMETABLE (Semester Grid)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class Timetable(models.Model):
    """
    Represents a full semester timetable (5x5 grid) for a specific class.
    """
    class Semester(models.IntegerChoices):
        SEM_1 = 1, _('Semester 1')
        SEM_2 = 2, _('Semester 2')

    class_group = models.ForeignKey(
        Class,
        on_delete=models.CASCADE,
        related_name='timetables',
    )
    academic_year = models.CharField(
        max_length=9,
        help_text='e.g. 2025-2026',
    )
    semester = models.IntegerField(
        choices=Semester.choices,
        default=Semester.SEM_1,
    )
    start_date = models.DateField()
    end_date = models.DateField()
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-academic_year', '-semester']
        constraints = [
            models.UniqueConstraint(
                fields=['class_group', 'academic_year', 'semester'],
                name='unique_class_semester_timetable'
            )
        ]

    def __str__(self):
        return f"{self.class_group} ({self.academic_year} Sem {self.semester})"


class TimetableSlot(models.Model):
    """
    Individual cell in the 5x5 grid.
    day_of_week: 1=Mon, 2=Tue, 3=Wed, 4=Thu, 5=Fri
    period_number: 1..5
    """
    class DayOfWeek(models.IntegerChoices):
        MONDAY    = 1, _('Monday')
        TUESDAY   = 2, _('Tuesday')
        WEDNESDAY = 3, _('Wednesday')
        THURSDAY  = 4, _('Thursday')
        FRIDAY    = 5, _('Friday')
        SATURDAY  = 6, _('Saturday')

    timetable = models.ForeignKey(
        Timetable,
        on_delete=models.CASCADE,
        related_name='slots',
    )
    day_of_week = models.IntegerField(
        choices=DayOfWeek.choices,
    )
    period_number = models.IntegerField(
        validators=[MinValueValidator(1), MaxValueValidator(5)],
    )
    teacher = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True, blank=True,
        related_name='assigned_slots',
        limit_choices_to={'role': 'teacher'},
    )
    subject = models.ForeignKey(
        Subject,
        on_delete=models.SET_NULL,
        null=True, blank=True,
        related_name='assigned_slots',
    )

    class Meta:
        ordering = ['day_of_week', 'period_number']
        constraints = [
            models.UniqueConstraint(
                fields=['timetable', 'day_of_week', 'period_number'],
                name='unique_grid_cell'
            )
        ]

    def __str__(self):
        return f"Day {self.day_of_week} P{self.period_number} - {self.timetable}"


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE SESSION  (linked to Timetable)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceSession(models.Model):
    """
    Created when a teacher starts attendance for a timetable slot.
    """
    class SessionStatus(models.TextChoices):
        OPEN   = 'open',   _('Open')
        CLOSED = 'closed', _('Closed')

    timetable_slot = models.ForeignKey(
        TimetableSlot,
        on_delete=models.CASCADE,
        related_name='sessions',
    )
    teacher = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
    )
    class_group = models.ForeignKey(
        Class,
        on_delete=models.CASCADE,
    )
    subject = models.ForeignKey(
        Subject,
        on_delete=models.CASCADE,
    )
    session_date = models.DateField()
    status = models.CharField(
        max_length=6,
        choices=SessionStatus.choices,
        default=SessionStatus.OPEN,
    )
    session_id = models.CharField(max_length=100, unique=True)  # UUID for QR
    
    # Dynamic Teacher Location (Captured when session opens)
    teacher_latitude = models.FloatField(null=True, blank=True)
    teacher_longitude = models.FloatField(null=True, blank=True)
    teacher_location_accuracy = models.FloatField(null=True, blank=True)  # in meters
    
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        # Prevent duplicate session for same timetable slot + date
        unique_together = ('timetable_slot', 'session_date')
        ordering = ['-created_at']

    def __str__(self):
        return f"Session {self.session_id[:8]}… — {self.class_group} ({self.session_date})"

    @property
    def is_active(self):
        return self.status == self.SessionStatus.OPEN


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE RECORD
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceRecord(models.Model):
    class Status(models.TextChoices):
        PRESENT = 'PRESENT', _('Present')
        ABSENT  = 'ABSENT',  _('Absent')

    student = models.ForeignKey(
        'accounts.StudentProfile',
        on_delete=models.CASCADE,
    )
    session = models.ForeignKey(
        AttendanceSession,
        on_delete=models.CASCADE,
        related_name='records',
    )
    status = models.CharField(
        max_length=10,
        choices=Status.choices,
        default=Status.ABSENT,
    )
    timestamp = models.DateTimeField(auto_now_add=True)
    gps_verified = models.BooleanField(default=False)
    face_verified = models.BooleanField(default=False)

    class Meta:
        unique_together = ('student', 'session')

    def save(self, *args, **kwargs):
        # Enforce that student's class matches the session's class
        if self.student.class_group != self.session.class_group:
            raise ValueError(
                f"Student class ({self.student.class_group}) does not match "
                f"session class ({self.session.class_group})"
            )
        super().save(*args, **kwargs)

    def __str__(self):
        return f"{self.student.user.reg_no} - {self.status}"

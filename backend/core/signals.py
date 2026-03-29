from django.db.models.signals import post_save, pre_save
from django.dispatch import receiver
from django.utils import timezone
from .models import Timetable, TimetableSlot, AttendanceSession

@receiver(post_save, sender=Timetable)
def create_timetable_slots(sender, instance, created, **kwargs):
    """
    Auto-generates the 25 fixed slots (5 days x 5 periods) 
    whenever a new Timetable is created.
    """
    if created:
        slots = []
        for day in range(1, 7):
            for period in range(1, 6):
                slots.append(
                    TimetableSlot(
                        timetable=instance,
                        day_of_week=day,
                        period_number=period
                    )
                )
        TimetableSlot.objects.bulk_create(slots)

@receiver(post_save, sender=TimetableSlot)
def cleanup_orphaned_sessions(sender, instance, **kwargs):
    """
    If a Slot's teacher or subject is cleared (SET_NULL), 
    any existing AttendanceSession for that slot (especially for TODAY) 
    should be removed to prevent 'ghost' data in student dashboards.
    """
    if instance.teacher is None or instance.subject is None:
        today = timezone.localdate()
        # Find and delete sessions for this slot
        # Usually we only care about TO-DAY to prevent confusion
        AttendanceSession.objects.filter(
            timetable_slot=instance,
            session_date=today
        ).delete()

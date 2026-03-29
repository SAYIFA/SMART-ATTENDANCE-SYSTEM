"""
Smart Attendance System – Admin Configuration
"""

from django.contrib import admin
from django.contrib.auth import get_user_model
from django.utils.html import format_html
from django.shortcuts import get_object_or_404, render, redirect
from django.urls import path, reverse
from django.contrib import messages
from django.db import transaction
from django.utils.translation import gettext_lazy as _
from .models import (
    Department, Subject, Class,
    Timetable, TimetableSlot, AttendanceSession, AttendanceRecord,
)
from accounts.models import StudentProfile

User = get_user_model()

# ═════════════════════════════════════════════════════════════════════
# Admin Site Customization
# ═════════════════════════════════════════════════════════════════════
admin.site.site_header = "Smart Attendance System"
admin.site.site_title = "SAS Admin"
admin.site.index_title = ""


# ═════════════════════════════════════════════════════════════════════
# Department
# ═════════════════════════════════════════════════════════════════════
@admin.register(Department)
class DepartmentAdmin(admin.ModelAdmin):
    list_display = ('name', 'code', 'class_count')
    search_fields = ('name', 'code')
    ordering = ('name',)

    def class_count(self, obj):
        count = Class.objects.filter(department=obj).count()
        return format_html(
            '<span style="background-color: #E8F5E9; color: #4CAF50; padding: 2px 10px; '
            'border-radius: 10px; font-weight: 500;">{}</span>',
            count,
        )
    class_count.short_description = 'Classes'


# ═════════════════════════════════════════════════════════════════════
# Subject
# ═════════════════════════════════════════════════════════════════════
@admin.register(Subject)
class SubjectAdmin(admin.ModelAdmin):
    list_display = ('name', 'code')
    search_fields = ('name', 'code')
    ordering = ('name',)


# ═════════════════════════════════════════════════════════════════════
# Class
# ═════════════════════════════════════════════════════════════════════
@admin.register(Class)
class ClassAdmin(admin.ModelAdmin):
    list_display = (
        '__str__', 'department', 'program_badge', 'year',
        'section', 'semester', 'student_count',
    )
    list_filter = ('department', 'program', 'year')
    search_fields = ('department__name', 'section')
    ordering = ('department', 'program', 'year', 'section')
    list_per_page = 20

    fieldsets = (
        (None, {'fields': ('department', 'program', 'year', 'section', 'semester')}),
    )

    def program_badge(self, obj):
        color = '#A67B5B' if obj.program == 'UG' else '#5D4037'
        return format_html(
            '<span style="background-color: {}; color: white; padding: 4px 10px; '
            'border-radius: 8px; font-size: 11px; font-weight: 600;">{}</span>',
            color, obj.get_program_display(),
        )
    program_badge.short_description = 'Program'

    def student_count(self, obj):
        count = obj.students.count()
        return format_html(
            '<span style="background-color: #E3F2FD; color: #1976D2; padding: 2px 10px; '
            'border-radius: 10px; font-weight: 500;">{}</span>',
            count,
        )
    student_count.short_description = 'Students'



# ═════════════════════════════════════════════════════════════════════
# Timetable & Slots  (5x5 Grid)
# ═════════════════════════════════════════════════════════════════════
class TimetableSlotInline(admin.TabularInline):
    model = TimetableSlot
    extra = 0
    can_delete = True
    fields = ('day_of_week', 'period_number', 'subject', 'teacher')
    ordering = ['day_of_week', 'period_number']


@admin.register(Timetable)
class TimetableAdmin(admin.ModelAdmin):
    list_display = (
        'class_group', 'academic_year', 'semester', 'start_date', 'end_date', 'view_grid_link'
    )
    list_filter = ('academic_year', 'semester', 'class_group__department')
    search_fields = ('class_group__department__name', 'academic_year')
    inlines = [TimetableSlotInline]
    list_per_page = 30

    def view_grid_link(self, obj):
        return format_html(
            '<a class="button" href="{}/grid/" style="background-color: var(--primary); color: white; '
            'padding: 4px 12px; border-radius: 6px; font-weight: 600; font-size: 11px;">VIEW GRID</a>',
            obj.id
        )
    view_grid_link.short_description = 'Grid Editor'

    def get_urls(self):
        urls = super().get_urls()
        custom_urls = [
            path('<int:timetable_id>/grid/', self.admin_site.admin_view(self.timetable_grid_view), name='timetable-grid'),
        ]
        return custom_urls + urls

    def change_view(self, request, object_id, form_url='', extra_context=None):
        """Redirect the standard change form directly to the Grid Editor."""
        from django.http import HttpResponseRedirect
        return HttpResponseRedirect(
            reverse('admin:timetable-grid', args=[object_id])
        )

    def timetable_grid_view(self, request, timetable_id):
        timetable = get_object_or_404(Timetable, pk=timetable_id)
        
        # Ranges for the 6x5 grid
        days = TimetableSlot.DayOfWeek.choices
        periods = range(1, 6)

        if request.method == 'POST':
            with transaction.atomic():
                for day_val, _ in days:
                    for p_num in periods:
                        subject_id = request.POST.get(f'slot_{day_val}_{p_num}_subject')
                        teacher_id = request.POST.get(f'slot_{day_val}_{p_num}_teacher')
                        
                        slot, created = TimetableSlot.objects.get_or_create(
                            timetable=timetable,
                            day_of_week=day_val,
                            period_number=p_num
                        )
                        
                        slot.subject_id = subject_id if subject_id else None
                        slot.teacher_id = teacher_id if teacher_id else None
                        slot.save()
            
            messages.success(request, f"Timetable grid for {timetable.class_group} saved successfully.")
            return redirect('..')

        # Prepare grid data for GET request (nested dict for easy lookup)
        slots = timetable.slots.all()
        grid_data = {d[0]: {p: {'subject_id': None, 'teacher_id': None} for p in periods} for d in days}
        for slot in slots:
            if slot.day_of_week in grid_data and slot.period_number in grid_data[slot.day_of_week]:
                grid_data[slot.day_of_week][slot.period_number] = {
                    'subject_id': slot.subject_id,
                    'teacher_id': slot.teacher_id
                }

        context = {
            **self.admin_site.each_context(request),
            'opts': self.model._meta,
            'timetable': timetable,
            'days': [{'val': d[0], 'label': d[1]} for d in days],
            'periods': periods,
            'grid_data': grid_data,
            'subjects': Subject.objects.all(),
            'teachers': User.objects.filter(role='teacher'),
            'title': f"Grid Editor: {timetable.class_group}",
        }
        return render(request, 'admin/core/timetable/timetable_grid.html', context)


# ═════════════════════════════════════════════════════════════════════
# Attendance Session
# ═════════════════════════════════════════════════════════════════════
@admin.register(AttendanceSession)
class AttendanceSessionAdmin(admin.ModelAdmin):
    list_display = (
        'session_id_short', 'class_group', 'subject',
        'teacher', 'session_date', 'timetable_slot', 'status_badge', 'record_count',
    )
    list_filter = ('status', 'class_group__department', 'session_date')
    search_fields = ('session_id', 'teacher__reg_no', 'class_group__department__name')
    readonly_fields = ('session_id', 'created_at')
    date_hierarchy = 'session_date'
    ordering = ['-created_at']
    list_per_page = 20

    def session_id_short(self, obj):
        short_id = obj.session_id[:8] + '...' if len(obj.session_id) > 8 else obj.session_id
        return format_html(
            '<code style="background-color: #F5E6D3; padding: 4px 8px; '
            'border-radius: 6px; font-family: monospace;">{}</code>',
            short_id,
        )
    session_id_short.short_description = 'Session ID'

    def status_badge(self, obj):
        if obj.status == 'open':
            return format_html(
                '<span style="background-color: #E8F5E9; color: #4CAF50; padding: 4px 12px; '
                'border-radius: 12px; font-weight: 600; font-size: 11px;">● OPEN</span>'
            )
        return format_html(
            '<span style="background-color: #FFEBEE; color: #D32F2F; padding: 4px 12px; '
            'border-radius: 12px; font-weight: 600; font-size: 11px;">○ CLOSED</span>'
        )
    status_badge.short_description = 'Status'

    def record_count(self, obj):
        present = obj.records.filter(status='PRESENT').count()
        total = obj.records.count()
        if total == 0:
            return format_html('<span style="color: #8D7B6C;">No records</span>')
        percentage = int((present / total) * 100) if total > 0 else 0
        color = '#4CAF50' if percentage >= 75 else ('#FF9800' if percentage >= 60 else '#D32F2F')
        return format_html(
            '<span style="color: {}; font-weight: 500;">{}/{} ({}%)</span>',
            color, present, total, percentage,
        )
    record_count.short_description = 'Attendance'


# ═════════════════════════════════════════════════════════════════════
# Attendance Record
# ═════════════════════════════════════════════════════════════════════
@admin.register(AttendanceRecord)
class AttendanceRecordAdmin(admin.ModelAdmin):
    list_display = (
        'student', 'session', 'status_badge', 'timestamp',
        'gps_status', 'face_status',
    )
    list_filter = ('status', 'gps_verified', 'face_verified')
    search_fields = ('student__user__reg_no', 'session__session_id')
    readonly_fields = ('timestamp',)
    date_hierarchy = 'timestamp'
    ordering = ['-timestamp']
    list_per_page = 30

    def status_badge(self, obj):
        if obj.status == 'PRESENT':
            return format_html(
                '<span style="background-color: #E8F5E9; color: #4CAF50; padding: 4px 12px; '
                'border-radius: 12px; font-weight: 600; font-size: 11px;">✓ PRESENT</span>'
            )
        return format_html(
            '<span style="background-color: #FFEBEE; color: #D32F2F; padding: 4px 12px; '
            'border-radius: 12px; font-weight: 600; font-size: 11px;">✗ ABSENT</span>'
        )
    status_badge.short_description = 'Status'

    def gps_status(self, obj):
        if obj.gps_verified:
            return format_html('<span style="color: #4CAF50;">✓</span>')
        return format_html('<span style="color: #D32F2F;">✗</span>')
    gps_status.short_description = 'GPS'

    def face_status(self, obj):
        if obj.face_verified:
            return format_html('<span style="color: #4CAF50;">✓</span>')
        return format_html('<span style="color: #D32F2F;">✗</span>')
    face_status.short_description = 'Face'

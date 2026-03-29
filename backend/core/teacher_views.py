"""
core/teacher_views.py
=====================
Teacher-specific API views:
  - QR generation (from timetable slot)
  - Session close
  - Active sessions list
  - Teacher classes (derived from timetable)
  - Today's timetable slots
"""

from rest_framework.views import APIView
from rest_framework.response import Response
from rest_framework import status
from rest_framework.permissions import IsAuthenticated
from django.utils import timezone
import uuid

from .models import Class, Subject, Timetable, TimetableSlot, AttendanceSession, AttendanceRecord
from .serializers import TimetableSerializer, TimetableSlotSerializer, AttendanceSessionSerializer
from .report_utils import generate_attendance_pdf
from accounts.models import StudentProfile
from .qr_utils import generate_qr_code
from .permissions import IsTeacher
from django.http import FileResponse
import io


PERIOD_TIMES = {
    1: ('09:00', '10:00'),
    2: ('10:00', '11:00'),
    3: ('11:00', '12:00'),
    4: ('13:00', '14:00'),
    5: ('14:00', '15:00'),
}

class GenerateQRView(APIView):
    """
    Teacher generates QR code for starting attendance session.

    POST /api/teacher/qr/generate/
    Body: {
        "timetable_id": 5    // required — the timetable slot to open attendance for
    }

    System auto-fills class_id, subject_id, teacher_id from the timetable slot.
    Prevents duplicate sessions for the same timetable slot + date.
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def post(self, request):
        slot_id = request.data.get('timetable_id')
        latitude = request.data.get('latitude')
        longitude = request.data.get('longitude')

        if not slot_id:
            return Response(
                {'error': 'timetable_id is required'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ── Verify timetable slot exists and belongs to this teacher ──
        try:
            slot = TimetableSlot.objects.select_related(
                'timetable', 'timetable__class_group', 'timetable__class_group__department', 'subject',
            ).get(id=slot_id, teacher=request.user)
        except TimetableSlot.DoesNotExist:
            return Response(
                {'error': 'Timetable slot not found or you don\'t have permission.'},
                status=status.HTTP_404_NOT_FOUND,
            )

        # ── Verify today matches the timetable slot day ──
        today_iso = timezone.localdate().isoweekday()
        if slot.day_of_week != today_iso:
            return Response(
                {'error': f'This slot is for day {slot.day_of_week}, but today is day {today_iso}.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ── Prevent duplicate session OR allow resuming ──
        today_date = timezone.localdate()
        existing_session = AttendanceSession.objects.filter(
            timetable_slot=slot, session_date=today_date,
        ).first()

        start_t, end_t = PERIOD_TIMES.get(slot.period_number, ('00:00', '00:00'))

        if existing_session:
            if existing_session.status == AttendanceSession.SessionStatus.OPEN:
                # Allow resuming
                qr_code_base64 = generate_qr_code(existing_session.session_id, return_format='base64')
                return Response({
                    'success': True,
                    'message': 'Resuming active session. ✅',
                    'session': {
                        'session_id': existing_session.session_id,
                        'timetable_id': slot.id,
                        'class': {
                            'id': slot.timetable.class_group.id,
                            'name': str(slot.timetable.class_group),
                            'program': slot.timetable.class_group.program,
                            'year': slot.timetable.class_group.year,
                            'section': slot.timetable.class_group.section,
                        },
                        'subject': {
                            'id': slot.subject.id,
                            'name': slot.subject.name,
                            'code': slot.subject.code,
                        },
                        'teacher': {
                            'reg_no': request.user.reg_no,
                            'name': request.user.name,
                            'department': request.user.department,
                        },
                        'day': slot.get_day_of_week_display(),
                        'time': f"{start_t} - {end_t}",
                        'created_at': existing_session.created_at.isoformat(),
                        'status': existing_session.status,
                    },
                    'qr_code': qr_code_base64,
                    'expires_at': (
                        existing_session.created_at + timezone.timedelta(hours=2)
                    ).isoformat(),
                }, status=status.HTTP_200_OK)
            else:
                # Session is CLOSED — The teacher wants a NEW session.
                # Delete the old closed session (and its records) to allow a fresh start.
                existing_session.delete()
                # Continue to create a new session...

        # ── Create attendance session ──
        session_uuid = str(uuid.uuid4())
        location_accuracy = request.data.get('location_accuracy')
        session = AttendanceSession.objects.create(
            timetable_slot=slot,
            teacher=request.user,
            class_group=slot.timetable.class_group,
            subject=slot.subject,
            session_date=today_date,
            status=AttendanceSession.SessionStatus.OPEN,
            session_id=session_uuid,
            teacher_latitude=float(latitude) if latitude is not None else None,
            teacher_longitude=float(longitude) if longitude is not None else None,
            teacher_location_accuracy=float(location_accuracy) if location_accuracy is not None else None,
        )

        # Generate QR code as base64 image
        qr_code_base64 = generate_qr_code(session_uuid, return_format='base64')

        return Response({
            'success': True,
            'message': 'QR code generated successfully! ✅',
            'session': {
                'session_id': session_uuid,
                'timetable_id': slot.id,
                'class': {
                    'id': slot.timetable.class_group.id,
                    'name': str(slot.timetable.class_group),
                    'program': slot.timetable.class_group.program,
                    'year': slot.timetable.class_group.year,
                    'section': slot.timetable.class_group.section,
                },
                'subject': {
                    'id': slot.subject.id,
                    'name': slot.subject.name,
                    'code': slot.subject.code,
                },
                'teacher': {
                    'reg_no': request.user.reg_no,
                    'name': request.user.name,
                    'department': request.user.department,
                },
                'day': slot.get_day_of_week_display(),
                'time': f"{start_t} - {end_t}",
                'created_at': session.created_at.isoformat(),
                'status': session.status,
            },
            'qr_code': qr_code_base64,
            'expires_at': (
                session.created_at + timezone.timedelta(hours=2)
            ).isoformat(),
        }, status=status.HTTP_201_CREATED)


class CloseSessionView(APIView):
    """
    Teacher closes an active attendance session.

    POST /api/teacher/session/close/
    Body: { "session_id": "uuid-here" }
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def post(self, request):
        session_id = request.data.get('session_id')
        if not session_id:
            return Response(
                {'error': 'session_id is required'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            session = AttendanceSession.objects.get(
                session_id=session_id,
                teacher=request.user,
            )
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'Session not found or you don\'t have permission'},
                status=status.HTTP_404_NOT_FOUND,
            )

        session.status = AttendanceSession.SessionStatus.CLOSED
        session.save()

        total_students = session.class_group.students.count()
        present_count = session.records.filter(status='PRESENT').count()

        return Response({
            'success': True,
            'message': 'Session closed successfully! ✅',
            'stats': {
                'total_students': total_students,
                'present': present_count,
                'absent': total_students - present_count,
                'attendance_percentage': (
                    round((present_count / total_students * 100), 2)
                    if total_students > 0 else 0
                ),
            },
        }, status=status.HTTP_200_OK)


class DeleteSessionView(APIView):
    """
    Teacher deletes an attendance session entirely.

    DELETE /api/teacher/session/delete/
    Body: { "session_id": "uuid-here" }
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def delete(self, request):
        session_id = request.data.get('session_id')
        if not session_id:
            return Response(
                {'error': 'session_id is required'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            session = AttendanceSession.objects.get(
                session_id=session_id,
                teacher=request.user,
            )
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'Session not found or you don\'t have permission'},
                status=status.HTTP_404_NOT_FOUND,
            )

        # Hard delete the session and cascade delete its records
        session.delete()

        return Response({
            'success': True,
            'message': 'Attendance session deleted successfully.',
        }, status=status.HTTP_200_OK)


class ActiveSessionsView(APIView):
    """
    GET /api/teacher/sessions/active/
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        sessions = AttendanceSession.objects.filter(
            teacher=request.user,
            status=AttendanceSession.SessionStatus.OPEN,
        ).select_related('class_group', 'subject')

        sessions_data = []
        for session in sessions:
            present_count = session.records.filter(status='PRESENT').count()
            total_students = session.class_group.students.count()

            sessions_data.append({
                'session_id': session.session_id,
                'class': str(session.class_group),
                'subject': session.subject.name,
                'created_at': session.created_at.isoformat(),
                'duration_minutes': int(
                    (timezone.now() - session.created_at).total_seconds() / 60
                ),
                'attendance': {
                    'present': present_count,
                    'total': total_students,
                    'percentage': (
                        round((present_count / total_students * 100), 2)
                        if total_students > 0 else 0
                    ),
                },
            })

        return Response({
            'active_sessions': sessions_data,
            'count': len(sessions_data),
        }, status=status.HTTP_200_OK)


class TeacherClassesView(APIView):
    """
    GET /api/teacher/classes/
    Returns classes the teacher is assigned to (via timetable).
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        teacher = request.user

        # Classes derived from timetable assignments
        assigned_class_ids = TimetableSlot.objects.filter(
            teacher=teacher,
        ).values_list('timetable__class_group', flat=True).distinct()

        classes = Class.objects.filter(id__in=assigned_class_ids).select_related(
            'department',
        )

        data = []
        for c in classes.distinct():
            data.append({
                'id': c.id,
                'name': str(c),
                'program': c.program,
                'year': c.year,
                'section': c.section,
                'department': c.department.code,
            })

        return Response(data, status=status.HTTP_200_OK)


class TodayTimetableView(APIView):
    """
    GET /api/teacher/timetable/today/
    Returns today's timetable slots for the logged-in teacher,
    along with session status (whether attendance has already been created).
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        teacher = request.user
        today_iso = timezone.localdate().isoweekday()
        today_name = timezone.localdate().strftime('%A')
        today_date = timezone.localdate()

        if today_iso > 6:  # Weekend (Sunday only now)
            return Response({'today': today_name, 'date': today_date.isoformat(), 'slots': [], 'count': 0}, status=status.HTTP_200_OK)

        slots = TimetableSlot.objects.filter(
            teacher=teacher,
            day_of_week=today_iso,
        ).select_related('timetable__class_group', 'timetable__class_group__department', 'subject', 'timetable')

        # Check which slots already have sessions today
        existing_sessions = AttendanceSession.objects.filter(
            teacher=teacher,
            session_date=today_date,
        ).values('timetable_slot_id', 'session_id', 'status')

        session_map = {
            s['timetable_slot_id']: {'id': s['session_id'], 'status': s['status']}
            for s in existing_sessions
        }

        data = []
        for slot in slots:
            session_info = session_map.get(slot.id)
            has_session = session_info is not None
            start_t, end_t = PERIOD_TIMES.get(slot.period_number, ('00:00', '00:00'))
            
            data.append({
                'id': slot.id,
                'class_group': slot.timetable.class_group.id,
                'class_name': str(slot.timetable.class_group),
                'subject': slot.subject.id,
                'subject_name': slot.subject.name,
                'subject_code': slot.subject.code,
                'day_of_week': slot.get_day_of_week_display(),
                'start_time': start_t,
                'end_time': end_t,
                'academic_year': slot.timetable.academic_year,
                'session_already_created': has_session,
                'active_session_id': session_info['id'] if session_info else None,
                'active_session_status': session_info['status'] if session_info else None,
            })

        return Response({
            'today': today_name,
            'date': today_date.isoformat(),
            'slots': data,
            'count': len(data),
        }, status=status.HTTP_200_OK)


class SessionAttendanceView(APIView):
    """
    GET /api/teacher/session/<session_id>/attendance/
    Returns ALL students in the session's class with their attendance status.
    Students without an attendance record appear as ABSENT.
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request, session_id):
        from accounts.models import StudentProfile
        from .models import AttendanceRecord

        try:
            session = AttendanceSession.objects.select_related(
                'class_group', 'subject', 'timetable_slot'
            ).get(session_id=session_id)
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'Session not found'},
                status=status.HTTP_404_NOT_FOUND,
            )

        if session.teacher != request.user:
            return Response(
                {'error': 'You do not have access to this session'},
                status=status.HTTP_403_FORBIDDEN,
            )

        students = StudentProfile.objects.filter(
            class_group=session.class_group
        ).select_related('user').order_by('user__reg_no')

        records = {
            r.student_id: r
            for r in AttendanceRecord.objects.filter(session=session)
        }

        student_list = []
        for sp in students:
            record = records.get(sp.id)
            if record:
                att_status = record.status
                marked_by = 'auto' if record.face_verified else 'manual'
            else:
                att_status = 'ABSENT'
                marked_by = 'none'

            student_list.append({
                'student_profile_id': sp.id,
                'reg_no': sp.user.reg_no,
                'name': sp.user.name or sp.user.reg_no,
                'status': att_status,
                'marked_by': marked_by,
            })
            
        start_t, end_t = PERIOD_TIMES.get(session.timetable_slot.period_number, ('00:00', '00:00'))

        return Response({
            'session_id': session.session_id,
            'session_status': session.status,
            'session_date': str(session.session_date),
            'subject': session.subject.name,
            'class_name': str(session.class_group),
            'period': f"{start_t}-{end_t}",
            'students': student_list,
            'total': len(student_list),
            'present': sum(1 for s in student_list if s['status'] == 'PRESENT'),
            'absent': sum(1 for s in student_list if s['status'] == 'ABSENT'),
        })


class UpdateSessionAttendanceView(APIView):
    """
    POST /api/teacher/session/<session_id>/attendance/update/
    Body: { "updates": [{"student_profile_id": 1, "status": "PRESENT"}, ...] }
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def post(self, request, session_id):
        from accounts.models import StudentProfile
        from .models import AttendanceRecord

        try:
            session = AttendanceSession.objects.get(session_id=session_id)
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'Session not found'},
                status=status.HTTP_404_NOT_FOUND,
            )

        if session.teacher != request.user:
            return Response(
                {'error': 'You do not have access to this session'},
                status=status.HTTP_403_FORBIDDEN,
            )

        updates = request.data.get('updates', [])
        if not updates:
            return Response(
                {'error': 'No updates provided'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        updated_count = 0
        created_count = 0

        for update in updates:
            sp_id = update.get('student_profile_id')
            new_status = update.get('status', 'ABSENT')
            if new_status not in ('PRESENT', 'ABSENT'):
                continue

            try:
                student = StudentProfile.objects.get(
                    id=sp_id, class_group=session.class_group
                )
            except StudentProfile.DoesNotExist:
                continue

            record, created = AttendanceRecord.objects.update_or_create(
                student=student,
                session=session,
                defaults={
                    'status': new_status,
                    'face_verified': False,
                    'gps_verified': False,
                },
            )
            if created:
                created_count += 1
            else:
                updated_count += 1

        return Response({
            'message': f'Attendance saved. {created_count} created, {updated_count} updated.',
            'created': created_count,
            'updated': updated_count,
        })


class SearchAttendanceView(APIView):
    """
    GET /api/teacher/attendance/search/?date=YYYY-MM-DD
    Finds classes the teacher has on the given date (via Timetable day_of_week)
    and returns all students in those classes, along with their attendance status
    (Present/Absent) if a record exists for that date, otherwise defaults to Absent.
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        from accounts.models import StudentProfile
        from .models import AttendanceSession, AttendanceRecord

        date_str = request.query_params.get('date')
        if not date_str:
            return Response({'error': 'date parameter is required (YYYY-MM-DD)'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            target_date = timezone.datetime.strptime(date_str, '%Y-%m-%d').date()
        except ValueError:
            return Response({'error': 'Invalid date format. Use YYYY-MM-DD'}, status=status.HTTP_400_BAD_REQUEST)

        # Convert day name to integer (1=Mon ... 5=Fri)
        day_number = target_date.isoweekday()  # 1=Mon, 7=Sun
        if day_number > 6:  # Only block Sunday
            return Response({'date': date_str, 'message': 'No classes on weekends', 'records': []})

        # 1. Find teacher's TimetableSlots for this weekday
        slots = TimetableSlot.objects.filter(
            teacher=request.user,
            day_of_week=day_number
        ).select_related('timetable__class_group', 'subject')

        day_name = target_date.strftime('%A')

        if not slots.exists():
            return Response({
                'date': date_str,
                'message': f'No classes scheduled for {day_name}',
                'records': []
            })

        results = []

        # 2. For each slot, get students and their attendance status
        for slot in slots:
            sessions = AttendanceSession.objects.filter(
                timetable_slot=slot,
                session_date=target_date,
                teacher=request.user
            )

            students = StudentProfile.objects.filter(
                class_group=slot.timetable.class_group
            ).select_related('user')

            existing_records = {}
            if sessions.exists():
                records = AttendanceRecord.objects.filter(session__in=sessions)
                for r in records:
                    existing_records[r.student_id] = r.status

            total_students = students.count()
            present_count = sum(
                1 for s in students
                if existing_records.get(s.id) == AttendanceRecord.Status.PRESENT
            )
            absent_count = total_students - present_count

            if total_students > 0:
                start_t, end_t = PERIOD_TIMES.get(slot.period_number, ('--:--', '--:--'))
                results.append({
                    'timetable_id': slot.id,
                    'subject': slot.subject.name if slot.subject else '',
                    'class_name': str(slot.timetable.class_group),
                    'period': f"{start_t} - {end_t}",
                    'total_students': total_students,
                    'present_count': present_count,
                    'absent_count': absent_count
                })

        return Response({
            'date': date_str,
            'records': results
        })


class AttendanceDetailView(APIView):
    """
    GET /api/teacher/attendance/details/?date=YYYY-MM-DD&timetable_id=X
    Returns the full student list for a specific timetable slot on a specific date.
    Used for lazy-loading attendance details when a teacher taps on a summary card.
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        from accounts.models import StudentProfile
        from .models import AttendanceSession, AttendanceRecord

        date_str = request.query_params.get('date')
        timetable_id = request.query_params.get('timetable_id')
        
        if not date_str or not timetable_id:
            return Response({'error': 'date and timetable_id parameters are required'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            target_date = timezone.datetime.strptime(date_str, '%Y-%m-%d').date()
        except ValueError:
            return Response({'error': 'Invalid date format. Use YYYY-MM-DD'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            slot = TimetableSlot.objects.select_related(
                'timetable__class_group', 'subject'
            ).get(id=timetable_id, teacher=request.user)
        except TimetableSlot.DoesNotExist:
            return Response({'error': 'Timetable slot not found'}, status=status.HTTP_404_NOT_FOUND)

        sessions = AttendanceSession.objects.filter(
            timetable_slot=slot,
            session_date=target_date,
            teacher=request.user
        )

        students = StudentProfile.objects.filter(class_group=slot.timetable.class_group).select_related('user')
        
        existing_records = {}
        if sessions.exists():
            records = AttendanceRecord.objects.filter(session__in=sessions)
            for r in records:
                existing_records[r.student_id] = r.status
        
        slot_records = []
        for student in students:
            current_status = existing_records.get(student.id, AttendanceRecord.Status.ABSENT)
            slot_records.append({
                'student_id': student.id,
                'reg_no': student.user.reg_no,
                'student_name': student.user.name,
                'status': current_status
            })
            
        return Response({
            'date': date_str,
            'timetable_id': slot.id,
            'students': slot_records
        })


class UpdateAttendanceView(APIView):
    """
    PUT /api/teacher/attendance/update/
    Accepts bulk attendance updates for a specific date and timetable slot.
    Body:
    {
        "date": "2026-03-20",
        "timetable_id": 5,
        "students": [
            {"student_id": 12, "status": "PRESENT"},
            {"student_id": 13, "status": "ABSENT"}
        ]
    }
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def put(self, request):
        from accounts.models import StudentProfile
        from .models import AttendanceSession, AttendanceRecord

        date_str = request.data.get('date')
        timetable_id = request.data.get('timetable_id')
        students_data = request.data.get('students')

        if not all([date_str, timetable_id, students_data]):
             return Response({'error': 'date, timetable_id, and students are required.'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            target_date = timezone.datetime.strptime(date_str, '%Y-%m-%d').date()
        except ValueError:
            return Response({'error': 'Invalid date format'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            slot = TimetableSlot.objects.select_related(
                'timetable__class_group', 'subject'
            ).get(id=timetable_id, teacher=request.user)
        except TimetableSlot.DoesNotExist:
            return Response({'error': 'Timetable slot not found or access denied.'}, status=status.HTTP_404_NOT_FOUND)

        # 1. Ensure an AttendanceSession exists for this date and slot
        session = AttendanceSession.objects.filter(
            timetable_slot=slot,
            session_date=target_date,
            teacher=request.user
        ).first()

        if not session:
            session_uuid = str(uuid.uuid4())
            session = AttendanceSession.objects.create(
                timetable_slot=slot,
                teacher=request.user,
                class_group=slot.timetable.class_group,
                subject=slot.subject,
                session_date=target_date,
                status=AttendanceSession.SessionStatus.CLOSED, # Manual entries don't need QR counting
                session_id=session_uuid,
            )

        # 2. Upsert records
        updated_count = 0
        for s_data in students_data:
            student_profile_id = s_data.get('student_id')
            status_val = s_data.get('status')
            
            if not student_profile_id or not status_val:
                continue

            # Ensure status is valid
            if status_val.upper() not in [AttendanceRecord.Status.PRESENT, AttendanceRecord.Status.ABSENT]:
                continue
                
            try:
                student = StudentProfile.objects.get(id=student_profile_id)
                if student.class_group != slot.timetable.class_group:
                    continue
                    
                record, created = AttendanceRecord.objects.update_or_create(
                    session=session,
                    student=student,
                    defaults={
                        'status': status_val.upper(),
                        'face_verified': False,
                        'gps_verified': False
                    }
                )
                updated_count += 1
            except StudentProfile.DoesNotExist:
                continue

        return Response({
            'success': True,
            'message': f'Successfully updated attendance for {updated_count} students.',
            'updated_count': updated_count
        })

class TeacherAttendanceReportView(APIView):
    """
    GET /api/teacher/attendance/report/?class_id=1&subject_id=2&range=weekly
    Generates and returns a PDF attendance report.
    """
    permission_classes = [IsAuthenticated, IsTeacher]

    def get(self, request):
        class_id = request.query_params.get('class_id')
        subject_id = request.query_params.get('subject_id')
        range_type = request.query_params.get('range', 'weekly') # 'weekly', 'monthly', or 'custom'
        start_date_str = request.query_params.get('start_date')
        end_date_str = request.query_params.get('end_date')

        if not class_id or not subject_id:
            return Response(
                {'error': 'class_id and subject_id are required'},
                status=status.HTTP_400_BAD_REQUEST
            )

        # ── Calculate Date Range ──
        today = timezone.localdate()
        
        if start_date_str and end_date_str:
            try:
                start_date = timezone.datetime.strptime(start_date_str, '%Y-%m-%d').date()
                end_date = timezone.datetime.strptime(end_date_str, '%Y-%m-%d').date()
            except ValueError:
                return Response({'error': 'Invalid date format. Use YYYY-MM-DD.'}, status=status.HTTP_400_BAD_REQUEST)
        elif range_type == 'weekly':
            # Start of current week (Monday)
            start_date = today - timezone.timedelta(days=today.weekday())
            end_date = start_date + timezone.timedelta(days=6)
        elif range_type == 'monthly':
            # Start of current month
            start_date = today.replace(day=1)
            # Find last day of month
            if today.month == 12:
                end_date = today.replace(year=today.year + 1, month=1, day=1) - timezone.timedelta(days=1)
            else:
                end_date = today.replace(month=today.month + 1, day=1) - timezone.timedelta(days=1)
        else:
            return Response({'error': 'Invalid range type or missing dates.'}, status=status.HTTP_400_BAD_REQUEST)

        try:
            pdf_bytes = generate_attendance_pdf(
                request.user, class_id, subject_id, start_date, end_date
            )
            
            filename = f"Attendance_Report_{range_type}_{today.strftime('%Y%m%d')}.pdf"
            
            response = FileResponse(
                io.BytesIO(pdf_bytes),
                content_type='application/pdf'
            )
            response['Content-Disposition'] = f'attachment; filename="{filename}"'
            return response

        except Exception as e:
            return Response(
                {'error': f'Failed to generate report: {str(e)}'},
                status=status.HTTP_500_INTERNAL_SERVER_ERROR
            )

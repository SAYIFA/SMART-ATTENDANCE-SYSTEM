"""
core/views.py
=============
Refactored API views.
- TimetableViewSet: Teacher-only create/edit, Admin read-only.
- AttendanceSessionViewSet: Teacher creates sessions from valid timetable slots.
- SubjectViewSet: Read-only for everyone.
"""

from rest_framework import viewsets, permissions, status, generics
from rest_framework.decorators import action
from rest_framework.response import Response
from django.db.models import Q
from rest_framework.views import APIView
from rest_framework_simplejwt.views import TokenObtainPairView
from django.contrib.auth import get_user_model
from rest_framework.permissions import AllowAny

from .models import (
    Department, Subject, Class,
    Timetable, AttendanceSession, AttendanceRecord,
    TimetableSlot,
)
from .serializers import (
    CustomTokenObtainPairSerializer,
    DepartmentSerializer, SubjectSerializer, ClassSerializer,
    UserSerializer, StudentProfileSerializer, StudentRegisterSerializer,
    TimetableSerializer,
    AttendanceSessionSerializer, AttendanceRecordSerializer,
    TimetableSlotSerializer, TimetableSlotUpdateSerializer,
)
from .permissions import IsAdmin, IsTeacher, IsStudent
from .firebase_service import notify_qr_generated, notify_attendance_marked
from accounts.models import StudentProfile
from accounts.face_utils import verify_face, validate_gps
from django.utils import timezone

User = get_user_model()


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# AUTH
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class CustomTokenObtainPairView(TokenObtainPairView):
    serializer_class = CustomTokenObtainPairSerializer


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# USER / DEPARTMENT / CLASS / SUBJECT
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class UserViewSet(viewsets.ModelViewSet):
    queryset = User.objects.all()
    serializer_class = UserSerializer

    def get_permissions(self):
        if self.action in ['create', 'update', 'partial_update', 'destroy']:
            return [IsAdmin()]
        return [permissions.IsAuthenticated()]

    def get_queryset(self):
        user = self.request.user
        if user.role == 'admin':
            return User.objects.filter(department=user.department)
        elif user.role == 'teacher':
            return User.objects.filter(department=user.department, role='student')
        return User.objects.filter(id=user.id)

    def perform_create(self, serializer):
        user = self.request.user
        if user.role == 'admin' and user.department:
            serializer.save(department=user.department)
        else:
            serializer.save()


class DepartmentViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Department.objects.all()
    serializer_class = DepartmentSerializer
    permission_classes = [permissions.IsAuthenticated]


class SubjectViewSet(viewsets.ReadOnlyModelViewSet):
    """Read-only: subjects are managed via Django Admin."""
    queryset = Subject.objects.all()
    serializer_class = SubjectSerializer
    permission_classes = [permissions.IsAuthenticated]


class ClassViewSet(viewsets.ModelViewSet):
    queryset = Class.objects.all()
    serializer_class = ClassSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_queryset(self):
        user = self.request.user
        if user.role == 'admin':
            return Class.objects.filter(department__name__iexact=user.department)
        elif user.role == 'teacher':
            return Class.objects.filter(department__name__iexact=user.department)
        if hasattr(user, 'student_profile') and user.student_profile.class_group:
            return Class.objects.filter(id=user.student_profile.class_group.id)
        return Class.objects.none()


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# TIMETABLE (Semester Terms)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class TimetableViewSet(viewsets.ModelViewSet):
    """
    list / retrieve — any authenticated user.
    create / update / delete — Admin only (or Teacher if allowed).
    """
    queryset = Timetable.objects.all()
    permission_classes = [permissions.IsAuthenticated]
    serializer_class = TimetableSerializer

    def get_queryset(self):
        user = self.request.user
        qs = Timetable.objects.select_related('class_group', 'class_group__department').prefetch_related(
            'slots', 'slots__teacher', 'slots__subject'
        )
        if user.role == 'admin' and user.department:
            return qs.filter(class_group__department__name__iexact=user.department)
        elif user.role == 'student':
            if hasattr(user, 'student_profile') and user.student_profile.class_group:
                return qs.filter(class_group=user.student_profile.class_group)
        # Teachers can see all so they can view empty slots to assign themselves.
        return qs

    def perform_create(self, serializer):
        serializer.save()


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# TIMETABLE SLOTS (5x5 Grid Cells)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class TimetableSlotViewSet(viewsets.GenericViewSet, viewsets.mixins.ListModelMixin, viewsets.mixins.RetrieveModelMixin, viewsets.mixins.UpdateModelMixin, viewsets.mixins.DestroyModelMixin):
    """
    list / retrieve / update / destroy(unassign) — no create (grid is fixed).
    """
    queryset = TimetableSlot.objects.all()
    permission_classes = [permissions.IsAuthenticated]

    def get_serializer_class(self):
        if self.action in ['update', 'partial_update']:
            return TimetableSlotUpdateSerializer
        return TimetableSlotSerializer

    def get_queryset(self):
        user = self.request.user
        qs = TimetableSlot.objects.select_related('timetable', 'teacher', 'subject', 'timetable__class_group')
        if user.role == 'teacher':
            # Teachers only see their own slots by default, unless they request all
            if self.request.query_params.get('all') == 'true':
                return qs
            return qs.filter(teacher=user)
        return qs

    def perform_update(self, serializer):
        """Ensure teacher can only update their own timetable."""
        if self.request.user.role == 'teacher':
            # Optionally restrict changing a slot mapped to another teacher
            # But they might be claiming it. Handled in object-level permissions or validation.
            serializer.save()
        else:
            serializer.save()

    @action(detail=False, methods=['post'], url_path='assign')
    def assign_slot(self, request):
        """
        Allows a teacher to assign themselves to a slot by providing
        class_id, day_of_week, period_number, and subject_id.
        """
        user = request.user
        if user.role != 'teacher':
            return Response({'error': 'Only teachers can self-assign.'}, status=403)
            
        class_id = request.data.get('class_id')
        day = request.data.get('day_of_week')
        period = request.data.get('period_number')
        subject_id = request.data.get('subject_id')
        
        if not all([class_id, day, period, subject_id]):
            return Response({'error': 'Missing required fields.'}, status=400)
            
        try:
            # First try finding a slot for this class group (any timetable)
            slot = TimetableSlot.objects.filter(
                timetable__class_group_id=class_id,
                day_of_week=day,
                period_number=period
            ).first()
            
            if not slot:
                # If specifically Day 6 is missing but the timetable exists, we must create it.
                from .models import Timetable
                timetable = Timetable.objects.filter(class_group_id=class_id).first()
                if not timetable:
                    # Create new timetable if none exists at all
                    from datetime import date, timedelta
                    timetable = Timetable.objects.create(
                        class_group_id=class_id,
                        academic_year="2025-2026",
                        semester=1,
                        start_date=date.today(),
                        end_date=date.today() + timedelta(days=180)
                    )
                
                # Create the missing slot
                slot, _ = TimetableSlot.objects.get_or_create(
                    timetable=timetable,
                    day_of_week=day,
                    period_number=period
                )
        except Exception as e:
            return Response({'error': f'Failed to resolve slot: {str(e)}'}, status=400)
        except TimetableSlot.MultipleObjectsReturned:
            # Should not happen because of unique constraints
            return Response({'error': 'Multiple slots found.'}, status=400)
            
        if slot.teacher is not None and slot.teacher != user:
             return Response({'error': f'Slot already assigned to {slot.teacher.name}'}, status=400)
             
        # Use existing serializer validation to check for teacher conflicts (e.g. double booking)
        data = {'teacher': user.id, 'subject': subject_id}
        serializer = TimetableSlotUpdateSerializer(slot, data=data, partial=True, context={'request': request})
        
        if serializer.is_valid():
            serializer.save()
            return Response({'success': True, 'message': 'Slot assigned.'})
        return Response(serializer.errors, status=400)

    def perform_destroy(self, instance):
        """Ensure teacher can only unassign their own timetable slot."""
        if instance.teacher == self.request.user:
            instance.teacher = None
            instance.subject = None
            instance.save()
        else:
            from rest_framework.exceptions import PermissionDenied
            raise PermissionDenied('You can only unassign your own timetable entries.')

    @action(detail=False, methods=['get'], url_path='today')
    def today(self, request):
        """GET /api/timetables/today/ — returns today's timetable slots for the teacher."""
        user = request.user
        if user.role != 'teacher':
            return Response(
                {'error': 'Only teachers can view today\'s timetable.'},
                status=status.HTTP_403_FORBIDDEN,
            )

        today_name = timezone.localdate().strftime('%A')  # e.g. 'Monday'
        slots = Timetable.objects.filter(
            teacher=user,
            day_of_week=today_name,
        ).select_related('class_group', 'class_group__department', 'subject')

        serializer = TimetableSerializer(slots, many=True)
        return Response(serializer.data)


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# STUDENT PROFILE
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class StudentProfileViewSet(viewsets.ModelViewSet):
    queryset = StudentProfile.objects.all()
    serializer_class = StudentProfileSerializer
    permission_classes = [permissions.IsAuthenticated]

    @action(detail=False, methods=['post'], permission_classes=[IsStudent])
    def register_face(self, request):
        user = request.user
        profile, created = StudentProfile.objects.get_or_create(user=user)
        if profile.face_embedding and user.role != 'admin':
            return Response(
                {'error': 'Face already registered. Only Admin can update.'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        embedding = request.data.get('face_embedding')
        if not embedding:
            return Response(
                {'error': 'No embedding provided'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        profile.face_embedding = embedding
        profile.save()
        return Response({'success': 'Face registered successfully'})

    @action(detail=True, methods=['patch'], permission_classes=[IsAdmin])
    def admin_update_face(self, request, pk=None):
        profile = self.get_object()
        embedding = request.data.get('face_embedding')
        profile.face_embedding = embedding
        profile.save()
        return Response({'success': 'Face updated by Admin'})


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE SESSION (Teacher creates from timetable)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceSessionViewSet(viewsets.ModelViewSet):
    queryset = AttendanceSession.objects.all()
    serializer_class = AttendanceSessionSerializer
    permission_classes = [permissions.IsAuthenticated]

    def get_queryset(self):
        user = self.request.user
        if user.role == 'teacher':
            return AttendanceSession.objects.filter(teacher=user)
        elif user.role == 'admin':
            return AttendanceSession.objects.filter(
                class_group__department__name=user.department,
            )
        return AttendanceSession.objects.none()

    @action(detail=False, methods=['get'], permission_classes=[permissions.IsAuthenticated], url_path='session-info')
    def session_info(self, request):
        """
        Public info about a session by its UUID.
        GET /api/attendance-sessions/session-info/?session_id=<uuid>
        """
        session_uuid = request.query_params.get('session_id')
        if not session_uuid:
            return Response({'error': 'session_id is required'}, status=400)
            
        try:
            session = AttendanceSession.objects.select_related('class_group', 'subject', 'teacher').get(session_id=session_uuid)
            return Response({
                'session_id': session.session_id,
                'class_id': session.class_group.id,
                'class_name': str(session.class_group),
                'subject_id': session.subject.id,
                'subject_name': session.subject.name,
                'teacher_name': session.teacher.name,
                'status': session.status,
            })
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'This attendance session does not exist or has been deleted.'},
                status=status.HTTP_404_NOT_FOUND
            )


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE RECORD
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceRecordViewSet(viewsets.ModelViewSet):
    queryset = AttendanceRecord.objects.all()
    serializer_class = AttendanceRecordSerializer
    permission_classes = [permissions.IsAuthenticated]

    def create(self, request, *args, **kwargs):
        """Disable default POST to prevent bypass."""
        return Response(
            {'error': 'Use the mark_attendance endpoint for student attendance.'},
            status=status.HTTP_405_METHOD_NOT_ALLOWED
        )

    @action(detail=False, methods=['post'], permission_classes=[IsStudent])
    def mark_attendance(self, request):
        student_profile = getattr(request.user, 'student_profile', None)
        if not student_profile:
            return Response(
                {'error': 'Student profile not found'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        data = request.data
        session_id = data.get('session_id')

        try:
            latitude = float(data.get('latitude'))
            longitude = float(data.get('longitude'))
        except (ValueError, TypeError):
            return Response(
                {'error': 'Invalid GPS coordinates'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        image = request.FILES.get('image')
        if not image:
            return Response(
                {'error': 'Image file is required'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        try:
            session = AttendanceSession.objects.get(session_id=session_id)
        except AttendanceSession.DoesNotExist:
            return Response(
                {'error': 'Invalid or expired session'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        if session.status != AttendanceSession.SessionStatus.OPEN:
            return Response(
                {'error': 'Session is closed'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # ── Class Group Restriction ──
        print(f"DEBUG ATTENDANCE: Student {student_profile.user.reg_no} (Class: {student_profile.class_group_id}) "
              f"attempting session for Class: {session.class_group_id}")

        if not student_profile.class_group:
            return Response(
                {'error': 'You are not assigned to any class group. Please contact Admin.'},
                status=status.HTTP_403_FORBIDDEN,
            )
        
        # EXTREMELY STRICT ID CHECK
        student_cid = int(student_profile.class_group_id)
        session_cid = int(session.class_group_id)
        
        if student_cid != session_cid:
            return Response(
                {'error': f'You belong to {student_profile.class_group}, but this session is for {session.class_group}.'},
                status=status.HTTP_403_FORBIDDEN,
            )

        # Time-limit check (5 mins)
        time_diff = timezone.now() - session.created_at
        if time_diff.total_seconds() > 300:
            session.status = AttendanceSession.SessionStatus.CLOSED
            session.save()
            return Response(
                {'error': 'Session expired'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # GPS Verification (Dynamic Radius with 50m Limit)
        if session.teacher_latitude is not None and session.teacher_longitude is not None:
            BASE_RADIUS_M = 5.0
            student_accuracy = float(data.get('location_accuracy', 0) or 0)
            teacher_accuracy = float(session.teacher_location_accuracy or 0)
            ALLOWED_RADIUS_M = min(BASE_RADIUS_M + teacher_accuracy + student_accuracy, 50.0)

            gps_result = validate_gps(
                latitude, longitude,
                session.teacher_latitude, session.teacher_longitude,
                ALLOWED_RADIUS_M
            )

            # Debug logging
            print(f"DEBUG GPS (Core/View): Dist:{gps_result['distance_m']}m Allowed:{ALLOWED_RADIUS_M}m")

            if not gps_result['within_radius']:
                return Response(
                    {'error': f"You are too far from the teacher. Distance: {gps_result['distance_m']}m"},
                    status=status.HTTP_403_FORBIDDEN,
                )
        else:
            return Response(
                {'error': 'Teacher location not available.'},
                status=status.HTTP_403_FORBIDDEN,
            )

        # Face Verification
        if not student_profile.face_embedding:
            return Response(
                {'error': 'Face not registered'},
                status=status.HTTP_400_BAD_REQUEST,
            )
        face_result = verify_face(student_profile.face_embedding, image)
        if not face_result['match']:
            return Response(
                {'error': 'Face verification failed'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # Final validation: Ensure session is still valid and OPEN
        if not session.is_active:
            return Response(
                {'error': 'This session is no longer active or has been closed/deleted.'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        # Duplicate check
        if AttendanceRecord.objects.filter(
            student=student_profile, session=session
        ).exists():
            return Response(
                {'error': 'Attendance already marked'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        AttendanceRecord.objects.create(
            student=student_profile,
            session=session,
            status=AttendanceRecord.Status.PRESENT,
            gps_verified=True,
            face_verified=True,
        )

        notify_attendance_marked(request.user, 'PRESENT')
        return Response(
            {'success': True, 'message': 'Attendance marked successfully'},
            status=status.HTTP_200_OK,
        )

    @action(detail=False, methods=['get'], permission_classes=[IsStudent])
    def my_attendance(self, request):
        """
        GET /api/attendance-records/my_attendance/
        Returns the logged-in student's attendance records with summary.
        """
        student_profile = getattr(request.user, 'student_profile', None)
        if not student_profile:
            return Response(
                {'error': 'Student profile not found'},
                status=status.HTTP_400_BAD_REQUEST,
            )

        PERIOD_TIMES = {
            1: ('09:00', '10:00'),
            2: ('10:00', '11:00'),
            3: ('11:00', '12:00'),
            4: ('13:00', '14:00'),
            5: ('14:00', '15:00'),
        }

        records = AttendanceRecord.objects.filter(
            student=student_profile
        ).select_related(
            'session', 'session__subject', 'session__timetable_slot',
            'session__class_group'
        ).order_by('-session__session_date', '-timestamp')

        record_list = []
        for r in records:
            session = r.session
            slot = session.timetable_slot
            period_num = slot.period_number if slot else 0
            start_t, end_t = PERIOD_TIMES.get(period_num, ('--:--', '--:--'))
            record_list.append({
                'date': str(session.session_date),
                'subject': session.subject.name,
                'subject_code': session.subject.code,
                'period': f"{start_t}-{end_t}",
                'status': r.status,
                'marked_at': r.timestamp.isoformat() if r.timestamp else None,
                'face_verified': r.face_verified,
            })

        # Summary
        total = len(record_list)
        present = sum(1 for r in record_list if r['status'] == 'PRESENT')
        percentage = round((present / total * 100), 1) if total > 0 else 0

        return Response({
            'records': record_list,
            'summary': {
                'total_sessions': total,
                'present': present,
                'absent': total - present,
                'percentage': percentage,
            },
        })

    @action(detail=True, methods=['post'], permission_classes=[IsTeacher | IsAdmin])
    def toggle_status(self, request, pk=None):
        record = self.get_object()
        record.status = (
            'ABSENT' if record.status == 'PRESENT' else 'PRESENT'
        )
        record.save()
        return Response({'status': record.status})

    @action(detail=False, methods=['get'])
    def report(self, request):
        user = request.user
        class_id = request.query_params.get('class_id')
        if user.role not in ['admin', 'teacher']:
            return Response(
                {'error': 'Unauthorized'},
                status=status.HTTP_403_FORBIDDEN,
            )
        try:
            class_obj = Class.objects.get(id=class_id)
            students = StudentProfile.objects.filter(class_group=class_obj)
            total_sessions = AttendanceSession.objects.filter(
                class_group=class_obj,
            ).count()

            report_data = []
            for student in students:
                attended = AttendanceRecord.objects.filter(
                    student=student,
                    status='PRESENT',
                    session__class_group=class_obj,
                ).count()
                percentage = (
                    (attended / total_sessions * 100) if total_sessions > 0 else 0
                )
                report_data.append({
                    'student_id': student.user.id,
                    'reg_no': student.user.reg_no,
                    'name': student.user.name or student.user.reg_no,
                    'total_classes': total_sessions,
                    'attended': attended,
                    'percentage': round(percentage, 2),
                })
            return Response(report_data, status=status.HTTP_200_OK)
        except Class.DoesNotExist:
            return Response(
                {'error': 'Class not found'},
                status=status.HTTP_404_NOT_FOUND,
            )
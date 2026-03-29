from django.urls import path, include
from rest_framework.routers import DefaultRouter
from rest_framework_simplejwt.views import TokenRefreshView
from .views import (
    CustomTokenObtainPairView,
    UserViewSet, DepartmentViewSet, SubjectViewSet, ClassViewSet,
    StudentProfileViewSet, TimetableViewSet, TimetableSlotViewSet,
    AttendanceSessionViewSet, AttendanceRecordViewSet,
)
from accounts.views import FaceRegisterView
from .teacher_views import (
    GenerateQRView,
    CloseSessionView,
    ActiveSessionsView,
    TeacherClassesView,
    TodayTimetableView,
    SessionAttendanceView,
    UpdateSessionAttendanceView,
    SearchAttendanceView,
    AttendanceDetailView,
    UpdateAttendanceView,
    TeacherAttendanceReportView,
    DeleteSessionView,
)

router = DefaultRouter()
router.register(r'users', UserViewSet)
router.register(r'departments', DepartmentViewSet)
router.register(r'subjects', SubjectViewSet)
router.register(r'classes', ClassViewSet)
router.register(r'student-profiles', StudentProfileViewSet)
router.register(r'timetables', TimetableViewSet)
router.register(r'timetable-slots', TimetableSlotViewSet)
router.register(r'attendance-sessions', AttendanceSessionViewSet)
router.register(r'attendance-records', AttendanceRecordViewSet)

urlpatterns = [
    path('', include(router.urls)),
    path('auth/login/', CustomTokenObtainPairView.as_view(), name='token_obtain_pair'),
    path('auth/refresh/', TokenRefreshView.as_view(), name='token_refresh'),
    path('student/face/register/', FaceRegisterView.as_view(), name='face-register'),

    # Teacher endpoints
    # --- TEACHER: MANUAL ATTENDANCE (DATE SEARCH) ---
    path('teacher/attendance/search/', SearchAttendanceView.as_view(), name='teacher-attendance-search'),
    path('teacher/attendance/details/', AttendanceDetailView.as_view(), name='teacher-attendance-details'),
    path('teacher/attendance/update/', UpdateAttendanceView.as_view(), name='teacher-attendance-update'),

    # --- TEACHER: SESSION-BASED ATTENDANCE ---
    path('teacher/qr/generate/', GenerateQRView.as_view(), name='generate-qr'),
    path('teacher/session/close/', CloseSessionView.as_view(), name='close-session'),
    path('teacher/session/delete/', DeleteSessionView.as_view(), name='delete-session'),
    path('teacher/sessions/active/', ActiveSessionsView.as_view(), name='active-sessions'),
    path('teacher/classes/', TeacherClassesView.as_view(), name='teacher-classes'),
    path('teacher/timetable/today/', TodayTimetableView.as_view(), name='teacher-today-timetable'),
    path('teacher/session/<str:session_id>/attendance/', SessionAttendanceView.as_view(), name='session-attendance'),
    path('teacher/session/<str:session_id>/attendance/update/', UpdateSessionAttendanceView.as_view(), name='update-session-attendance'),
    path('teacher/attendance/report/', TeacherAttendanceReportView.as_view(), name='teacher-attendance-report'),
]

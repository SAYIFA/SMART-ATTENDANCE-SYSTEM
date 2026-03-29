"""
core/serializers.py
===================
Serializers for the refactored schema:
  Subject, Class, Timetable (slot), AttendanceSession, AttendanceRecord.
"""

from rest_framework import serializers
from django.contrib.auth import get_user_model
from django.db.models import Q
from .models import (
    Department, Subject, Class, Timetable, TimetableSlot, AttendanceSession, AttendanceRecord,
)
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer
from accounts.models import StudentProfile

User = get_user_model()


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# AUTH
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class CustomTokenObtainPairSerializer(TokenObtainPairSerializer):
    @classmethod
    def get_token(cls, user):
        token = super().get_token(user)
        token['role'] = user.role
        token['department'] = user.department
        if hasattr(user, 'student_profile') and user.student_profile.class_group:
            token['class_id'] = user.student_profile.class_group.id
        return token


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# CORE MODELS
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class DepartmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Department
        fields = '__all__'


class SubjectSerializer(serializers.ModelSerializer):
    class Meta:
        model = Subject
        fields = '__all__'


class ClassSerializer(serializers.ModelSerializer):
    department_name = serializers.CharField(source='department.name', read_only=True)

    class Meta:
        model = Class
        fields = '__all__'


class UserSerializer(serializers.ModelSerializer):
    class_id = serializers.IntegerField(write_only=True, required=False)

    class Meta:
        model = User
        fields = ('id', 'reg_no', 'name', 'role', 'department', 'class_id')
        extra_kwargs = {'password': {'write_only': True}}

    def create(self, validated_data):
        password = validated_data.pop('password', None)
        class_id = validated_data.pop('class_id', None)
        instance = self.Meta.model(**validated_data)
        if password is not None:
            instance.set_password(password)
        instance.save()

        if instance.role == 'student' and class_id:
            try:
                class_obj = Class.objects.get(id=class_id)
                profile, _ = StudentProfile.objects.get_or_create(user=instance)
                profile.class_group = class_obj
                profile.save()
            except Class.DoesNotExist:
                pass
        return instance


class StudentProfileSerializer(serializers.ModelSerializer):
    user = UserSerializer(read_only=True)
    class_group_details = ClassSerializer(source='class_group', read_only=True)

    class Meta:
        model = StudentProfile
        fields = ('id', 'user', 'class_group', 'class_group_details', 'face_embedding')


class StudentRegisterSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True)

    class Meta:
        model = User
        fields = ['reg_no', 'password', 'department']

    def create(self, validated_data):
        password = validated_data.pop('password')
        user = User(
            reg_no=validated_data['reg_no'],
            department=validated_data.get('department', ''),
            role='student',
        )
        user.set_password(password)
        user.save()
        return user


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# TIMETABLE & SLOTS (5x5 Grid)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class TimetableSlotSerializer(serializers.ModelSerializer):
    """Read serializer for individual grid cells."""
    teacher_name = serializers.CharField(source='teacher.name', read_only=True, default='')
    teacher_reg_no = serializers.CharField(source='teacher.reg_no', read_only=True, default='')
    subject_name = serializers.CharField(source='subject.name', read_only=True, default='')
    subject_code = serializers.CharField(source='subject.code', read_only=True, default='')
    class_name = serializers.CharField(source='timetable.class_group.__str__', read_only=True, default='')
    class_group = serializers.IntegerField(source='timetable.class_group.id', read_only=True)
    academic_year = serializers.CharField(source='timetable.academic_year', read_only=True, default='')
    start_time = serializers.SerializerMethodField()
    end_time = serializers.SerializerMethodField()
    day_of_week_name = serializers.SerializerMethodField()

    PERIOD_TIMES = {
        1: ('09:00', '10:00'),
        2: ('10:00', '11:00'),
        3: ('11:00', '12:00'),
        4: ('13:00', '14:00'),
        5: ('14:00', '15:00'),
    }
    DAY_NAMES = {1: 'Monday', 2: 'Tuesday', 3: 'Wednesday', 4: 'Thursday', 5: 'Friday'}

    def get_start_time(self, obj):
        return self.PERIOD_TIMES.get(obj.period_number, ('', ''))[0]

    def get_end_time(self, obj):
        return self.PERIOD_TIMES.get(obj.period_number, ('', ''))[1]

    def get_day_of_week_name(self, obj):
        return self.DAY_NAMES.get(obj.day_of_week, '')

    class Meta:
        model = TimetableSlot
        fields = (
            'id', 'timetable', 'class_group', 'class_name',
            'day_of_week', 'day_of_week_name', 'period_number',
            'start_time', 'end_time', 'academic_year',
            'teacher', 'teacher_name', 'teacher_reg_no',
            'subject', 'subject_name', 'subject_code',
        )
        read_only_fields = ('id', 'timetable', 'day_of_week', 'period_number')


class TimetableSerializer(serializers.ModelSerializer):
    """Read serializer for the Term Timetable, optionally including slots."""
    class_name = serializers.CharField(source='class_group.__str__', read_only=True)
    slots = TimetableSlotSerializer(many=True, read_only=True)

    class Meta:
        model = Timetable
        fields = (
            'id', 'class_group', 'class_name', 'academic_year', 
            'semester', 'start_date', 'end_date', 'created_at', 'slots'
        )
        read_only_fields = ('id', 'created_at')


class TimetableSlotUpdateSerializer(serializers.ModelSerializer):
    """
    Write serializer used when assigning a teacher and subject to a specific slot.
    """
    class Meta:
        model = TimetableSlot
        fields = ('teacher', 'subject')

    def validate(self, attrs):
        teacher = attrs.get('teacher')
        
        # If unassigning, no conflict check needed
        if not teacher:
            return attrs

        # Ensure this specific teacher is not already booked for this exact day + period 
        # in ANY other active timetable.
        slot = self.instance
        if not slot:
            raise serializers.ValidationError("Cannot create new slots. Can only update existing slots.")

        overlapping = TimetableSlot.objects.filter(
            teacher=teacher,
            day_of_week=slot.day_of_week,
            period_number=slot.period_number,
        ).exclude(pk=slot.pk)

        # To be purely strict, we should also check if the parent Timetable dates overlap,
        # but joining the timetable date helps precision.
        overlapping = overlapping.filter(
            timetable__start_date__lte=slot.timetable.end_date,
            timetable__end_date__gte=slot.timetable.start_date
        )

        if overlapping.exists():
            teacher_name = teacher.name if teacher.name else "The selected teacher"
            raise serializers.ValidationError(
                {'conflict': f"{teacher_name} is already assigned to another class during this period."}
            )

        return attrs


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE SESSION
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceSessionSerializer(serializers.ModelSerializer):
    teacher_name = serializers.CharField(source='teacher.name', read_only=True)
    class_name = serializers.SerializerMethodField()
    subject_name = serializers.CharField(source='subject.name', read_only=True)
    timetable_detail = TimetableSlotSerializer(source='timetable_slot', read_only=True)

    class Meta:
        model = AttendanceSession
        fields = '__all__'
        read_only_fields = ('session_id', 'created_at')

    def get_class_name(self, obj):
        return str(obj.class_group) if obj.class_group else ''


# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# ATTENDANCE RECORD
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
class AttendanceRecordSerializer(serializers.ModelSerializer):
    student_name = serializers.CharField(source='student.user.reg_no', read_only=True)
    reg_no = serializers.CharField(source='student.user.reg_no', read_only=True)

    class Meta:
        model = AttendanceRecord
        fields = '__all__'
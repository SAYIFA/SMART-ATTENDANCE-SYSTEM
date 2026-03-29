"""
accounts/admin.py
=================
Django Admin configuration for user management.

SYSTEM POLICY:
- This is the ONLY way to create users (students, teachers).
- Superuser creates accounts, assigns reg_no, initial password, role, department, class.
- must_change_password is True by default → user must change password on first login.
"""

from django.contrib import admin
from django.contrib.auth import get_user_model
from django.contrib.auth.admin import UserAdmin as BaseUserAdmin
from django.contrib.auth.models import Group
from rest_framework_simplejwt.token_blacklist.models import OutstandingToken, BlacklistedToken

# Hide Django's default Group model since we use custom Roles
admin.site.unregister(Group)

# Hide SimpleJWT's raw security tokens from the dashboard (they are managed automatically by the backend)
admin.site.unregister(OutstandingToken)
admin.site.unregister(BlacklistedToken)
from django.utils.html import format_html
from django.utils.translation import gettext_lazy as _
from django.urls import reverse
from .models import StudentProfile
from core.models import Class

User = get_user_model()


class StudentProfileInline(admin.StackedInline):
    """Inline StudentProfile on User admin (only visible for student users)."""
    model = StudentProfile
    can_delete = False
    verbose_name_plural = 'Student Profile'
    extra = 1  # Always show one blank form so class_group can be assigned
    readonly_fields = ('face_registered', 'embedding_count', 'face_registered_at')
    fields = ('class_group', 'face_registered', 'embedding_count', 'face_registered_at')


@admin.register(User)
class UserAdmin(BaseUserAdmin):
    list_display = ('get_full_name_styled', 'reg_no', 'role', 'department',
                    'must_change_password', 'is_active', 'is_staff')
    list_filter = ('role', 'department', 'is_active', 'must_change_password')
    search_fields = ('reg_no', 'name', 'department')
    ordering = ('name',)
    list_per_page = 25
    list_editable = ('is_active',)

    @admin.display(description='Full Name')
    def get_full_name_styled(self, obj):
        return format_html(
            '<span style="font-weight: 600; color: #5D4037;">{}</span>',
            obj.name
        )

    # Main edit form
    fieldsets = (
        (None, {'fields': ('reg_no', 'password')}),
        (_('Personal Info'), {'fields': ('name', 'role', 'department')}),
        (_('Security'), {
            'fields': ('must_change_password',),
            'description': 'When checked, user will be forced to change password on next login.',
        }),
        (_('Permissions'), {
            'fields': ('is_active', 'is_staff', 'is_superuser', 'groups', 'user_permissions'),
            'classes': ('collapse',),
        }),
        (_('Important Dates'), {
            'fields': ('last_login', 'date_joined'),
            'classes': ('collapse',),
        }),
    )

    # Create new user form
    add_fieldsets = (
        (_('Account Credentials'), {
            'classes': ('wide',),
            'fields': ('reg_no', 'password1', 'password2'),
            'description': 'Set the registration number and initial password.',
        }),
        (_('Role & Assignment'), {
            'classes': ('wide',),
            'fields': ('name', 'role', 'department'),
            'description': 'Assign role, department. For students, select a Class Group below.',
        }),
    )

    def get_form(self, request, obj=None, **kwargs):
        form = super().get_form(request, obj, **kwargs)
        
        # Restrict role choices to Teacher and Student only (no Admin)
        if 'role' in form.base_fields:
            from django import forms as dforms
            form.base_fields['role'].choices = [
                ('teacher', 'Teacher'),
                ('student', 'Student'),
            ]
        
        if not obj:
            # Add class_group field to the creation form with "Plus" icon
            from django import forms
            from django.contrib.admin.widgets import RelatedFieldWidgetWrapper
            
            db_field = StudentProfile._meta.get_field('class_group')
            widget = RelatedFieldWidgetWrapper(
                forms.Select(),
                db_field.remote_field,
                self.admin_site,
                can_add_related=True
            )
            form.base_fields['class_group'] = forms.ModelChoiceField(
                queryset=Class.objects.all(),
                required=False,
                label=_('Class Group (For Students)'),
                widget=widget
            )
        return form

    def save_model(self, request, obj, form, change):
        super().save_model(request, obj, form, change)
        if not change and obj.role == 'student':
            class_group = form.cleaned_data.get('class_group')
            if class_group:
                StudentProfile.objects.get_or_create(user=obj, defaults={'class_group': class_group})

    # Show StudentProfile inline only for student users
    def get_inline_instances(self, request, obj=None):
        if obj and obj.role == 'student':
            return [StudentProfileInline(self.model, self.admin_site)]
        return []

    # Custom actions
    actions = ['reset_password_flag', 'deactivate_users', 'activate_users']

    @admin.action(description='Force password change on next login')
    def reset_password_flag(self, request, queryset):
        count = queryset.update(must_change_password=True)
        self.message_user(request, f'{count} user(s) will be forced to change password.')

    @admin.action(description='Deactivate selected users')
    def deactivate_users(self, request, queryset):
        count = queryset.update(is_active=False)
        self.message_user(request, f'{count} user(s) deactivated.')

    @admin.action(description='Activate selected users')
    def activate_users(self, request, queryset):
        count = queryset.update(is_active=True)
        self.message_user(request, f'{count} user(s) activated.')


@admin.register(StudentProfile)
class StudentProfileAdmin(admin.ModelAdmin):
    list_display = ('get_student_name', 'get_reg_no', 'display_class_group', 'face_registered',
                    'embedding_count', 'action_buttons_refined')
    list_filter = ('face_registered', 'class_group')
    search_fields = ('user__reg_no', 'user__name')
    readonly_fields = ('face_registered', 'embedding_count', 'face_registered_at',
                       'face_embedding')
    list_per_page = 25
    list_display_links = ('get_student_name', 'get_reg_no')
    # Removed list_editable — edit class group via the pencil (edit page)

    @admin.display(description='Class Group')
    def display_class_group(self, obj):
        """Show the assigned class group in a clean styled box."""
        label = str(obj.class_group) if obj.class_group else '---------'
        color = '#5D4037' if obj.class_group else '#B8A99A'
        return format_html(
            '<div style="'
            'min-width:200px; border:1.5px solid #F5E6D3; background:#FDF8F3; '
            'border-radius:8px; padding:6px 14px; font-size:13px; '
            'color:{color}; display:inline-flex; align-items:center; '
            'justify-content:space-between; gap:8px; cursor:default;">'
            '<span>{label}</span>'
            '<span style="color:#B8A99A; font-size:10px;">&#x25BC;</span>'
            '</div>',
            color=color, label=label
        )

    @admin.display(description='Student Name')
    def get_student_name(self, obj):
        return format_html(
            '<span style="font-weight: 600; color: #5D4037;">{}</span>',
            obj.user.name
        )
    fieldsets = (
        ('Student Info', {'fields': ('user', 'class_group')}),
        ('Face Registration', {
            'fields': ('face_registered', 'embedding_count', 'face_registered_at'),
            'classes': ('collapse',),
        }),
    )

    @admin.display(description='Reg No')
    def get_reg_no(self, obj):
        return obj.user.reg_no

    @admin.display(description='Actions')
    def action_buttons_refined(self, obj):
        edit_url   = reverse('admin:accounts_studentprofile_change', args=[obj.pk])
        delete_url = reverse('admin:accounts_studentprofile_delete', args=[obj.pk])
        
        return format_html(
            '<a href="{}" title="Edit" style="margin:2px;text-decoration:none;font-size:16px;">✏️</a>'
            '<a href="{}" title="Delete" style="margin:2px;text-decoration:none;font-size:16px;">❌</a>',
            edit_url, delete_url
        )

from django import forms
from django.contrib import admin

from .models import OTPChallenge, User


class UserAdminForm(forms.ModelForm):
    class Meta:
        model = User
        fields = "__all__"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["first_name"].required = True
        self.fields["last_name"].required = True


@admin.register(User)
class UserAdmin(admin.ModelAdmin):
    form = UserAdminForm
    list_display = ("phone_number", "first_name", "last_name", "display_name", "province", "province_verified", "is_staff", "is_active", "date_joined")
    list_filter = ("province", "province_verified", "is_staff", "is_active", "is_superuser")
    search_fields = ("phone_number", "first_name", "last_name", "display_name", "province")
    readonly_fields = ("password", "last_login", "date_joined")
    fields = (
        "phone_number", "first_name", "last_name", "display_name", "province",
        "province_verified", "is_active", "is_staff", "is_superuser", "groups",
        "user_permissions", "password", "last_login", "date_joined",
    )

    def has_module_permission(self, request):
        return request.user.is_superuser

    def has_view_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_add_permission(self, request):
        return request.user.is_superuser

    def has_change_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_delete_permission(self, request, obj=None):
        return request.user.is_superuser


@admin.register(OTPChallenge)
class OTPChallengeAdmin(admin.ModelAdmin):
    list_display = ("phone_number", "created_at", "expires_at", "consumed_at", "attempts")
    readonly_fields = (
        "phone_number", "code_digest", "created_at", "expires_at",
        "consumed_at", "attempts", "request_ip",
    )
    search_fields = ("phone_number",)

    def has_add_permission(self, request):
        return False

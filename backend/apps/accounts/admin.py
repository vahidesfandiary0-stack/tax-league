from django.contrib import admin, messages
from django.utils import timezone

from .models import OTPChallenge, User


@admin.register(User)
class UserAdmin(admin.ModelAdmin):
    list_display = (
        "phone_number", "display_name", "province", "province_verified",
        "city", "city_verified", "is_staff", "is_active", "date_joined",
    )
    list_filter = (
        "province", "province_verified", "city", "city_verified",
        "is_staff", "is_active", "is_superuser",
    )
    search_fields = ("phone_number", "display_name", "province", "city")
    readonly_fields = (
        "password", "last_login", "date_joined",
        "province_verified_at", "province_verified_by",
        "city_verified_at", "city_verified_by",
    )
    fields = (
        "phone_number", "display_name", "province", "province_verified",
        "province_verified_at", "province_verified_by",
        "city", "city_verified", "city_verified_at", "city_verified_by",
        "is_active", "is_staff", "is_superuser", "groups", "user_permissions",
        "password", "last_login", "date_joined",
    )

    def save_model(self, request, obj, form, change):
        old = User.objects.get(pk=obj.pk) if change else None
        if obj.province != (old.province if old else ""):
            obj.province_verified = False
            obj.province_verified_at = None
            obj.province_verified_by = None
            obj.city_verified = False
            obj.city_verified_at = None
            obj.city_verified_by = None
        elif old and obj.city != old.city:
            obj.city_verified = False
            obj.city_verified_at = None
            obj.city_verified_by = None

        if obj.province_verified:
            if not obj.province:
                obj.province_verified = False
                self.message_user(request, "برای تأیید استان ابتدا استان را ثبت کنید.", messages.ERROR)
            elif (
                not old
                or not old.province_verified
                or old.province_verified_at is None
                or old.province_verified_by_id is None
            ):
                obj.province_verified_at = timezone.now()
                obj.province_verified_by = request.user
        else:
            obj.province_verified_at = None
            obj.province_verified_by = None

        if obj.city_verified:
            if not obj.province_verified or not obj.province or not obj.city:
                obj.city_verified = False
                self.message_user(
                    request, "تأیید شهر به استان و شهر ثبت‌شده و استان تأییدشده نیاز دارد.",
                    messages.ERROR,
                )
            elif (
                not old
                or not old.city_verified
                or old.city_verified_at is None
                or old.city_verified_by_id is None
            ):
                obj.city_verified_at = timezone.now()
                obj.city_verified_by = request.user
        else:
            obj.city_verified_at = None
            obj.city_verified_by = None
        super().save_model(request, obj, form, change)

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


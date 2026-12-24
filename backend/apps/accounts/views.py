from django.contrib.auth import get_user_model
from django.db import transaction
import json
from .models import TaxAuditProgress
from django.utils import timezone
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.throttling import AnonRateThrottle
from rest_framework.response import Response
from rest_framework.views import APIView

from .otp import issue_challenge, verify_challenge
from .locations import get_provinces, get_cities
from .serializers import (RequestOTPSerializer, VerifyOTPSerializer, ProfileLocationSerializer, DisplayNameSerializer)
from .sms import SMSDeliveryError, SMSDeliveryNotConfigured, send_login_code
from .throttles import PhoneNumberScopedRateThrottle

User = get_user_model()


class RequestOTPView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "otp_phone_request"
    throttle_classes = [AnonRateThrottle, PhoneNumberScopedRateThrottle]

    def post(self, request):
        serializer = RequestOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone_number"]
        ip = request.META.get("REMOTE_ADDR")

        challenge = None
        try:
            challenge, code = issue_challenge(phone, ip)
            send_login_code(phone, code)
        except SMSDeliveryError as exc:
            if challenge is not None:
                challenge.consumed_at = timezone.now()
                challenge.save(update_fields=["consumed_at"])
            detail = (
                "ارسال پیامک هنوز پیکربندی نشده است."
                if isinstance(exc, SMSDeliveryNotConfigured)
                else "ارسال پیامک در حال حاضر ممکن نیست؛ دوباره تلاش کنید."
            )
            return Response(
                {"detail": detail},
                status=status.HTTP_503_SERVICE_UNAVAILABLE,
            )
        return Response(
            {"detail": "اگر شماره معتبر باشد، کد ورود ارسال می‌شود."},
            status=status.HTTP_200_OK,
        )


def update_user_location(user, province=None, city=None):
    province = province.strip() if isinstance(province, str) else None
    city = city.strip() if isinstance(city, str) else None
    changed = []
    if province is not None and province != user.province:
        user.province = province
        user.province_verified = False
        user.province_verified_at = None
        user.province_verified_by = None
        user.city = city or ""
        user.city_verified = False
        user.city_verified_at = None
        user.city_verified_by = None
        changed.extend(["province", "province_verified", "province_verified_at", "province_verified_by",
                        "city", "city_verified", "city_verified_at", "city_verified_by"])
    elif city is not None and city != user.city:
        user.city = city
        user.city_verified = False
        user.city_verified_at = None
        user.city_verified_by = None
        changed.extend(["city", "city_verified", "city_verified_at", "city_verified_by"])
    if changed:
        user.save(update_fields=changed)


class LocationsView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def get(self, request):
        province = request.query_params.get("province")
        if province is not None and province not in get_provinces():
            return Response(
                {"detail": "استان انتخاب‌شده معتبر نیست."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        return Response({
            "provinces": get_provinces(),
            "cities": get_cities(province) if province else [],
        })


class ProfileLocationView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response({
            "id": user.pk, "province": user.province, "province_verified": user.province_verified,
            "province_verified_at": user.province_verified_at, "city": user.city,
            "city_verified": user.city_verified, "city_verified_at": user.city_verified_at,
        })

    def patch(self, request):
        return Response(
            {"detail": "استان و شهر پس از ثبت‌نام قابل ویرایش نیستند."},
            status=status.HTTP_403_FORBIDDEN,
        )


class ProfileNameView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response({
            "id": user.pk,
            "display_name": user.display_name,
            "display_name_change_count": user.display_name_change_count,
            "display_name_changes_remaining": max(0, 2 - user.display_name_change_count),
            "display_name_locked": user.display_name_change_count >= 2,
        })

    def post(self, request):
        serializer = DisplayNameSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        requested_name = serializer.validated_data["display_name"]

        with transaction.atomic():
            user = User.objects.select_for_update().get(pk=request.user.pk)

            if user.display_name != requested_name:
                if user.is_superuser:
                    user.display_name = requested_name
                    user.save(update_fields=["display_name"])
                elif user.display_name_change_count >= 2:
                    return Response(
                        {"detail": "مهلت انتخاب و تغییر نام شما به پایان رسیده است."},
                        status=status.HTTP_403_FORBIDDEN,
                    )
                else:
                    user.display_name = requested_name
                    user.display_name_change_count += 1
                    user.save(update_fields=[
                        "display_name", "display_name_change_count"
                    ])

        return Response({
            "display_name": user.display_name,
            "display_name_change_count": user.display_name_change_count,
            "display_name_changes_remaining": max(0, 2 - user.display_name_change_count),
            "display_name_locked": user.display_name_change_count >= 2,
        })


class VerifyOTPView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "otp_phone_verify"
    throttle_classes = [AnonRateThrottle, PhoneNumberScopedRateThrottle]

    def post(self, request):
        serializer = VerifyOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone_number"]
        code = serializer.validated_data["code"]
        province = serializer.validated_data.get("province")
        city = serializer.validated_data.get("city")
        with transaction.atomic():
            # هیچ اطلاعاتی درباره وجود حساب یا موقعیت ثبت‌شده آن
            # پیش از تأیید موفق کد OTP بررسی یا افشا نمی‌شود.
            if not verify_challenge(phone, code):
                return Response(
                    {"detail": "کد نامعتبر یا منقضی شده است."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            existing = User.objects.filter(phone_number=phone).first()
            is_privileged = bool(
                existing and (existing.is_staff or existing.is_superuser)
            )

            if is_privileged:
                # مدیران موجود برای ورود نیازی به انتخاب موقعیت ندارند.
                province = None
                city = None
            elif existing is None or not existing.province or not existing.city:
                if not province or not city:
                    return Response(
                        {"detail": "برای تکمیل ثبت‌نام، انتخاب استان و شهر الزامی است."},
                        status=status.HTTP_400_BAD_REQUEST,
                    )
                if existing and existing.province and existing.province != province:
                    return Response(
                        {"detail": "استان ثبت‌شده حساب قابل تغییر نیست."},
                        status=status.HTTP_400_BAD_REQUEST,
                    )
                if existing and existing.city and existing.city != city:
                    return Response(
                        {"detail": "شهر ثبت‌شده حساب قابل تغییر نیست."},
                        status=status.HTTP_400_BAD_REQUEST,
                    )
            elif province and city and (
                province != existing.province or city != existing.city
            ):
                return Response(
                    {"detail": "موقعیت ثبت‌شده حساب قابل تغییر نیست."},
                    status=status.HTTP_400_BAD_REQUEST,
                )

            user, _ = User.objects.get_or_create(phone_number=phone)

            if province and city:
                now = timezone.now()
                changed = []
                if not user.province:
                    user.province = province
                    changed.append("province")
                if not user.city:
                    user.city = city
                    changed.append("city")

                if user.province == province and user.city == city:
                    if not user.province_verified:
                        user.province_verified = True
                        user.province_verified_at = now
                        user.province_verified_by = None
                        changed.extend([
                            "province_verified", "province_verified_at",
                            "province_verified_by",
                        ])
                    if not user.city_verified:
                        user.city_verified = True
                        user.city_verified_at = now
                        user.city_verified_by = None
                        changed.extend([
                            "city_verified", "city_verified_at",
                            "city_verified_by",
                        ])
                if changed:
                    user.save(update_fields=list(dict.fromkeys(changed)))

            token, _ = Token.objects.get_or_create(user=user)

        return Response({
            "token": token.key,
            "user": {
                "id": user.pk,
                "phone_number": user.phone_number,
                "display_name": user.display_name,
            },
        })


class TaxAuditProgressView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        progress, _ = TaxAuditProgress.objects.get_or_create(user=request.user)
        return Response({
            "payload": progress.payload,
            "revision": progress.revision,
            "updated_at": progress.updated_at,
        })

    def put(self, request):
        payload = request.data.get("payload")
        expected_revision = request.data.get("revision")
        if not isinstance(payload, dict):
            return Response(
                {"detail": "ساختار پیشرفت بازی معتبر نیست."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        try:
            serialized_payload = json.dumps(
                payload,
                ensure_ascii=False,
                separators=(",", ":"),
                allow_nan=False,
            ).encode("utf-8")
        except (TypeError, ValueError):
            return Response(
                {"detail": "اطلاعات پیشرفت باید فقط شامل مقادیر معتبر JSON باشد."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if len(serialized_payload) > 262144:
            return Response(
                {"detail": "حجم اطلاعات پیشرفت بیش از حد مجاز است."},
                status=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE,
            )
        if (
            not isinstance(expected_revision, int)
            or isinstance(expected_revision, bool)
            or expected_revision < 0
        ):
            return Response(
                {"detail": "نسخه همگام‌سازی معتبر نیست."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        with transaction.atomic():
            progress, _ = TaxAuditProgress.objects.select_for_update().get_or_create(
                user=request.user
            )
            if expected_revision != progress.revision:
                return Response(
                    {
                        "detail": "نسخه پیشرفت روی سرور تغییر کرده است؛ ابتدا اطلاعات تازه را دریافت کن.",
                        "payload": progress.payload,
                        "revision": progress.revision,
                    },
                    status=status.HTTP_409_CONFLICT,
                )
            progress.payload = payload
            progress.revision += 1
            progress.save(update_fields=["payload", "revision", "updated_at"])

        return Response({
            "payload": progress.payload,
            "revision": progress.revision,
            "updated_at": progress.updated_at,
        })

from django.contrib.auth import get_user_model
from django.db import transaction
from django.utils import timezone
from rest_framework import status
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .otp import issue_challenge, verify_challenge
from .serializers import RequestOTPSerializer, VerifyOTPSerializer, ProfileLocationSerializer
from .sms import SMSDeliveryError, SMSDeliveryNotConfigured, send_login_code

User = get_user_model()


class RequestOTPView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "otp_request"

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
        changed.extend([
            "province", "province_verified", "province_verified_at",
            "province_verified_by", "city", "city_verified",
            "city_verified_at", "city_verified_by",
        ])
    elif city is not None and city != user.city:
        user.city = city
        user.city_verified = False
        user.city_verified_at = None
        user.city_verified_by = None
        changed.extend(["city", "city_verified", "city_verified_at", "city_verified_by"])
    if changed:
        user.save(update_fields=changed)


class ProfileLocationView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        user = request.user
        return Response({
            "province": user.province,
            "province_verified": user.province_verified,
            "province_verified_at": user.province_verified_at,
            "city": user.city,
            "city_verified": user.city_verified,
            "city_verified_at": user.city_verified_at,
        })

    def patch(self, request):
        serializer = ProfileLocationSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        update_user_location(
            request.user,
            province=serializer.validated_data["province"],
            city=serializer.validated_data.get("city", ""),
        )
        return self.get(request)


class VerifyOTPView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]
    throttle_scope = "otp_verify"

    def post(self, request):
        serializer = VerifyOTPSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        phone = serializer.validated_data["phone_number"]
        code = serializer.validated_data["code"]
        is_new_user = not User.objects.filter(phone_number=phone).exists()
        if is_new_user and (
            not serializer.validated_data.get("province")
            or not serializer.validated_data.get("city")
        ):
            return Response(
                {"detail": "برای ساخت حساب جدید، ثبت استان و شهر الزامی است."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        with transaction.atomic():
            if not verify_challenge(phone, code):
                return Response(
                    {"detail": "کد نامعتبر یا منقضی شده است."},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            user, _ = User.objects.get_or_create(phone_number=phone)
            update_user_location(
                user,
                province=serializer.validated_data.get("province"),
                city=serializer.validated_data.get("city"),
            )
            token, _ = Token.objects.get_or_create(user=user)

        return Response({
            "token": token.key,
            "user": {
                "id": user.pk,
                "phone_number": user.phone_number,
                "display_name": user.display_name,
            },
        })

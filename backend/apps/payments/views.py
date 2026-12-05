from pathlib import Path

from django.core.exceptions import ValidationError as DjangoValidationError
from django.http import FileResponse
from django.utils import timezone
from rest_framework import status
from rest_framework.exceptions import NotFound, PermissionDenied, ValidationError
from rest_framework.generics import ListAPIView, RetrieveAPIView
from rest_framework.parsers import FormParser, MultiPartParser
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.subscriptions.models import SubscriptionPlan, UserSubscription
from apps.exams.models import Exam
from .models import PaymentOrder
from .serializers import (
    CreateOrderSerializer, PaymentOrderSerializer, SubmitPaymentSerializer,
    SubscriptionPlanSerializer,
)
from .bazaar import verify_and_activate_bazaar_subscription
from .services import (
    create_exam_order, create_subscription_order, get_payment_instructions,
    submit_payment,
)


def service_error(exc):
    return ValidationError({"detail": exc.messages if hasattr(exc, "messages") else str(exc)})


class SubscriptionPlanListView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = SubscriptionPlanSerializer

    DEFAULT_PLANS = (
        ("monthly", "اشتراک یک‌ماهه", 30, 1_990_000),
        ("quarterly", "اشتراک سه‌ماهه", 90, 4_990_000),
        ("annual", "اشتراک یک‌ساله", 365, 14_990_000),
    )

    def get_queryset(self):
        # Seed missing defaults at catalog-read time, not during migrations.
        # Existing administrator-configured plans are never overwritten.
        for period, title, duration_days, price_irr in self.DEFAULT_PLANS:
            SubscriptionPlan.objects.get_or_create(
                period=period,
                defaults={
                    "title": title,
                    "duration_days": duration_days,
                    "price_irr": price_irr,
                    "is_active": True,
                },
            )
        return SubscriptionPlan.objects.filter(is_active=True)


class MySubscriptionView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        from django.utils import timezone
        now = timezone.now()
        subscription = UserSubscription.objects.filter(
            user=request.user,
            status=UserSubscription.Status.ACTIVE,
            starts_at__lte=now,
            ends_at__gt=now,
        ).select_related("plan").order_by("-ends_at").first()
        if not subscription:
            return Response({"active": False, "ends_at": None, "plan": None})
        return Response({
            "active": True,
            "plan": subscription.plan.title,
            "starts_at": subscription.starts_at,
            "ends_at": subscription.ends_at,
        })


class PaymentInstructionsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        has_payment_order = PaymentOrder.objects.filter(
            user=request.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            status__in=[
                PaymentOrder.Status.AWAITING_PAYMENT,
                PaymentOrder.Status.REJECTED,
            ],
        ).exists()
        if not has_payment_order:
            return Response({
                "configured": False,
                "detail": "پس از انتخاب طرح و ایجاد سفارش، اطلاعات کارت مقصد نمایش داده می‌شود.",
            })
        instructions = get_payment_instructions()
        if not instructions:
            return Response({
                "configured": False,
                "detail": "اطلاعات پرداخت هنوز توسط مدیر تنظیم نشده است.",
            })
        return Response({"configured": True, **instructions})


class PaymentOrderListView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = PaymentOrderSerializer

    def get_queryset(self):
        return PaymentOrder.objects.filter(user=self.request.user).select_related("plan", "exam")


class CreatePaymentOrderView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        serializer = CreateOrderSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            if data["product_type"] == PaymentOrder.ProductType.SUBSCRIPTION:
                order = create_subscription_order(request.user, data["plan_id"])
            else:
                order = create_exam_order(request.user, data["exam_id"])
        except (DjangoValidationError, SubscriptionPlan.DoesNotExist, Exam.DoesNotExist) as exc:
            raise service_error(exc)
        return Response(PaymentOrderSerializer(order).data, status=status.HTTP_201_CREATED)


class SubmitPaymentView(APIView):
    permission_classes = [IsAuthenticated]
    parser_classes = [MultiPartParser, FormParser]

    def post(self, request, order_id):
        serializer = SubmitPaymentSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        data = serializer.validated_data
        try:
            order = submit_payment(
                order_id, request.user, data["receipt"],
                data.get("tracking_code", ""), data.get("note", ""),
            )
        except PaymentOrder.DoesNotExist:
            raise NotFound("سفارش پیدا نشد.")
        except DjangoValidationError as exc:
            raise service_error(exc)
        return Response(PaymentOrderSerializer(order).data)


class AdminReceiptDownloadView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, order_id):
        if not (
            request.user.is_superuser
            or (request.user.is_staff and request.user.has_perm("payments.view_paymentorder"))
        ):
            raise PermissionDenied("فقط مسئولان مجاز پرداخت به رسیدها دسترسی دارند.")
        try:
            order = PaymentOrder.objects.get(pk=order_id)
        except PaymentOrder.DoesNotExist:
            return Response({"detail": "سفارش پیدا نشد."}, status=404)
        if not order.receipt:
            return Response({"detail": "رسیدی برای این سفارش ثبت نشده است."}, status=404)
        return FileResponse(
            order.receipt.open("rb"),
            as_attachment=True,
            filename=Path(order.receipt.name).name,
        )


class PaymentOrderDetailView(RetrieveAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = PaymentOrderSerializer
    lookup_url_kwarg = "order_id"

    def get_queryset(self):
        return PaymentOrder.objects.filter(user=self.request.user).select_related("plan", "exam")


class BazaarSubscriptionVerifyView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_scope = "bazaar_verify"

    def post(self, request):
        product_id = request.data.get("product_id")
        purchase_token = request.data.get("purchase_token")
        if not isinstance(product_id, str) or not isinstance(purchase_token, str):
            raise ValidationError({"detail": "شناسه طرح و شناسه خرید الزامی است."})
        try:
            purchase, created = verify_and_activate_bazaar_subscription(
                request.user, product_id, purchase_token
            )
        except DjangoValidationError as exc:
            raise service_error(exc)
        is_active = purchase.valid_until > timezone.now()
        return Response({
            "verified": True,
            "activated": is_active,
            "already_processed": not created,
            "product_id": purchase.product_id,
            "valid_until": purchase.valid_until,
            "auto_renewing": purchase.auto_renewing,
        }, status=status.HTTP_200_OK)


class BazaarSubscriptionRestoreView(APIView):
    permission_classes = [IsAuthenticated]
    throttle_scope = "bazaar_verify"

    def post(self, request):
        purchases = request.data.get("purchases")
        if not isinstance(purchases, list) or len(purchases) > 20:
            raise ValidationError({
                "purchases": "فهرست خریدها الزامی است و حداکثر ۲۰ مورد می‌تواند داشته باشد."
            })
        restored = []
        rejected = []
        for item in purchases:
            if not isinstance(item, dict):
                rejected.append({"verified": False, "detail": "ساختار خرید معتبر نیست."})
                continue
            product_id = item.get("product_id")
            purchase_token = item.get("purchase_token")
            try:
                purchase, created = verify_and_activate_bazaar_subscription(
                    request.user, product_id, purchase_token
                )
                restored.append({
                    "verified": True,
                    "active": purchase.valid_until > timezone.now(),
                    "product_id": purchase.product_id,
                    "valid_until": purchase.valid_until,
                    "already_processed": not created,
                })
            except DjangoValidationError as exc:
                rejected.append({
                    "verified": False,
                    "product_id": product_id if isinstance(product_id, str) else "",
                    "detail": exc.messages if hasattr(exc, "messages") else str(exc),
                })
        return Response({"restored": restored, "rejected": rejected})

import hashlib
import uuid

from django.db import IntegrityError, transaction
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework import status
from rest_framework.exceptions import APIException, NotFound, ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.subscriptions.models import SubscriptionPlan, UserSubscription
from .bazaar import (
    BazaarConfigurationError,
    BazaarVerificationError,
    ensure_bazaar_ready,
    verify_bazaar_subscription,
)
from .models import BazaarSubscriptionPurchase, PaymentOrder


PRODUCT_IDS = {
    "monthly": "raqtiva_monthly",
    "quarterly": "raqtiva_quarterly",
    "annual": "raqtiva_annual",
}


class BazaarServiceUnavailable(APIException):
    status_code = status.HTTP_503_SERVICE_UNAVAILABLE
    default_detail = "سرویس تأیید پرداخت کافه‌بازار در حال حاضر آماده نیست."
    default_code = "bazaar_unavailable"


def _token_digest(token):
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def _verify_and_activate(order, user, product_id, purchase_token, verified=None):
    if not isinstance(purchase_token, str) or not purchase_token.strip() or len(purchase_token) > 4096:
        raise ValidationError({"purchase_token": "توکن خرید معتبر نیست."})
    if (
        order.user_id != user.id
        or order.product_type != PaymentOrder.ProductType.SUBSCRIPTION
        or not order.plan_id
    ):
        raise NotFound("سفارش اشتراک پیدا نشد.")

    expected_product = PRODUCT_IDS.get(order.plan.period)
    if product_id != expected_product:
        raise ValidationError({"product_id": "شناسه محصول با طرح سفارش مطابقت ندارد."})

    if verified is None:
        try:
            verified = verify_bazaar_subscription(product_id, purchase_token)
        except BazaarConfigurationError as exc:
            raise BazaarServiceUnavailable(str(exc)) from exc
        except BazaarVerificationError as exc:
            raise ValidationError({"detail": str(exc)}) from exc

    expected_payload = f"raqtiva:{order.pk}"
    if verified.get("developer_payload") != expected_payload:
        raise ValidationError(
            {"detail": "شناسه سفارش خرید با حساب فعلی مطابقت ندارد؛ خرید فعال نشد."}
        )

    digest = _token_digest(purchase_token)
    linked_digest = (
        _token_digest(verified["linked_purchase_token"])
        if verified.get("linked_purchase_token")
        else ""
    )

    with transaction.atomic():
        locked = (
            PaymentOrder.objects.select_for_update()
            .select_related("user", "plan")
            .get(pk=order.pk, user=user)
        )
        if locked.status not in (
            PaymentOrder.Status.AWAITING_PAYMENT,
            PaymentOrder.Status.REJECTED,
            PaymentOrder.Status.APPROVED,
        ):
            raise ValidationError("این سفارش در وضعیت قابل تأیید نیست.")

        duplicate = BazaarSubscriptionPurchase.objects.filter(
            purchase_token_hash=digest
        ).exclude(order=locked).exists()
        if duplicate:
            raise ValidationError("این توکن خرید قبلاً به سفارش دیگری متصل شده است.")
        replaced = BazaarSubscriptionPurchase.objects.filter(
            linked_subscription_token_hash=digest
        ).exclude(order=locked).exists()
        if replaced:
            raise ValidationError("این توکن با خرید جدیدتری جایگزین شده و قابل بازیابی نیست.")

        purchase = BazaarSubscriptionPurchase.objects.select_for_update().filter(
            order=locked
        ).first()
        if purchase and purchase.purchase_token_hash != digest:
            raise ValidationError("این سفارش قبلاً به توکن خرید دیگری متصل شده است.")
        if locked.status == PaymentOrder.Status.APPROVED and not purchase:
            raise ValidationError("سفارش تأییدشده سابقه تأیید کافه‌بازار ندارد.")

        subscription = UserSubscription.objects.select_for_update().filter(
            source_order=locked
        ).first()

        # Bazaar links replacement/upgrade purchases to the previous token.
        # Revoke the prior entitlement for this same account before granting
        # the replacement; never let a linked token move entitlement across accounts.
        if linked_digest:
            previous_purchase = (
                BazaarSubscriptionPurchase.objects.select_for_update()
                .select_related("order")
                .filter(purchase_token_hash=linked_digest)
                .first()
            )
            if previous_purchase and previous_purchase.order.user_id != user.id:
                raise ValidationError("توکن پیوندی خرید متعلق به حساب دیگری است.")
            if previous_purchase and previous_purchase.order_id != locked.pk:
                previous_subscription = UserSubscription.objects.select_for_update().filter(
                    source_order=previous_purchase.order
                ).first()
                if previous_subscription and previous_subscription.status == UserSubscription.Status.ACTIVE:
                    previous_subscription.ends_at = min(
                        previous_subscription.ends_at, verified["purchased_at"]
                    )
                    previous_subscription.status = UserSubscription.Status.REVOKED
                    previous_subscription.save(update_fields=["ends_at", "status"])

        if purchase:
            purchase.purchased_at = verified["purchased_at"]
            purchase.valid_until = verified["expires_at"]
            purchase.auto_renewing = verified["auto_renewing"]
            purchase.linked_subscription_token_hash = linked_digest
            purchase.verified_at = timezone.now()
            purchase.save(update_fields=[
                "purchased_at", "valid_until", "auto_renewing",
                "linked_subscription_token_hash", "verified_at",
            ])
            if subscription is None:
                raise ValidationError("سابقه خرید با اشتراک فعال‌شده سازگار نیست.")
            subscription.starts_at = verified["purchased_at"]
            subscription.ends_at = verified["expires_at"]
            subscription.status = UserSubscription.Status.ACTIVE
            subscription.save(update_fields=["starts_at", "ends_at", "status"])
        else:
            try:
                purchase = BazaarSubscriptionPurchase.objects.create(
                    order=locked,
                    product_id=product_id,
                    purchase_token_hash=digest,
                    linked_subscription_token_hash=linked_digest,
                    purchased_at=verified["purchased_at"],
                    valid_until=verified["expires_at"],
                    auto_renewing=verified["auto_renewing"],
                    verified_at=timezone.now(),
                )
            except IntegrityError as exc:
                raise ValidationError("این توکن خرید قبلاً ثبت شده است.") from exc

            if subscription is not None:
                raise ValidationError("برای این سفارش قبلاً اشتراک ثبت شده ولی دفتر خرید بازار موجود نیست.")
            subscription = UserSubscription.objects.create(
                user=user,
                plan=locked.plan,
                starts_at=verified["purchased_at"],
                ends_at=verified["expires_at"],
                status=UserSubscription.Status.ACTIVE,
                source_order=locked,
            )

        locked.payment_provider = PaymentOrder.PaymentProvider.CAFEBAZAAR
        locked.status = PaymentOrder.Status.APPROVED
        locked.review_note = "پرداخت اشتراک توسط سرور از کافه‌بازار تأیید شد."
        locked.reviewed_at = timezone.now()
        locked.save(update_fields=[
            "payment_provider", "status", "review_note", "reviewed_at", "updated_at"
        ])
        return subscription


class BazaarCreateOrderView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        product_id = request.data.get("product_id")
        if product_id not in PRODUCT_IDS.values():
            raise ValidationError({"product_id": "شناسه محصول کافه‌بازار معتبر نیست."})
        try:
            ensure_bazaar_ready()
        except (BazaarConfigurationError, BazaarVerificationError) as exc:
            raise BazaarServiceUnavailable(str(exc)) from exc

        period = next(key for key, value in PRODUCT_IDS.items() if value == product_id)
        plan = get_object_or_404(SubscriptionPlan, period=period, is_active=True)
        with transaction.atomic():
            type(request.user).objects.select_for_update().get(pk=request.user.pk)
            order = PaymentOrder.objects.filter(
                user=request.user,
                product_type=PaymentOrder.ProductType.SUBSCRIPTION,
                payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
                plan=plan,
                status=PaymentOrder.Status.AWAITING_PAYMENT,
            ).order_by("-created_at").first()
            if order is None:
                order = PaymentOrder.objects.create(
                    user=request.user,
                    product_type=PaymentOrder.ProductType.SUBSCRIPTION,
                    payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
                    plan=plan,
                    amount_irr=plan.price_irr,
                    plan_duration_days_snapshot=plan.duration_days,
                )
        return Response(
            {"id": str(order.pk), "product_id": product_id},
            status=status.HTTP_201_CREATED,
        )


class BazaarVerifyOrderView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, order_id):
        order = get_object_or_404(
            PaymentOrder.objects.select_related("plan"),
            pk=order_id,
            user=request.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
        )
        subscription = _verify_and_activate(
            order,
            request.user,
            request.data.get("product_id"),
            request.data.get("purchase_token"),
        )
        return Response({
            "verified": True,
            "active": subscription.starts_at <= timezone.now() < subscription.ends_at,
            "plan": subscription.plan.title,
            "ends_at": subscription.ends_at,
        })


class BazaarRestoreView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request):
        product_id = request.data.get("product_id")
        token = request.data.get("purchase_token")
        if product_id not in PRODUCT_IDS.values():
            raise ValidationError({"product_id": "شناسه محصول کافه‌بازار معتبر نیست."})
        if not isinstance(token, str) or not token.strip() or len(token) > 4096:
            raise ValidationError({"purchase_token": "توکن خرید الزامی و معتبر است."})

        digest = _token_digest(token)
        purchase = (
            BazaarSubscriptionPurchase.objects.select_related("order__plan")
            .filter(
                purchase_token_hash=digest,
                product_id=product_id,
                order__user=request.user,
            )
            .first()
        )
        verified = None
        if purchase is not None:
            order = purchase.order
        else:
            # Recover a purchase whose local pending token was lost after checkout:
            # the signed-in account must own the original server-created order UUID
            # embedded in CafeBazaar's server-verified developerPayload.
            try:
                verified = verify_bazaar_subscription(product_id, token)
            except BazaarConfigurationError as exc:
                raise BazaarServiceUnavailable(str(exc)) from exc
            except BazaarVerificationError as exc:
                raise ValidationError({"detail": str(exc)}) from exc

            payload = verified.get("developer_payload", "")
            prefix = "raqtiva:"
            if not isinstance(payload, str) or not payload.startswith(prefix):
                raise NotFound("خرید به سفارش معتبر لیگ متصل نیست.")
            try:
                order_id = uuid.UUID(payload[len(prefix):])
            except (ValueError, AttributeError) as exc:
                raise NotFound("شناسه سفارش خرید معتبر نیست.") from exc
            period = next(key for key, value in PRODUCT_IDS.items() if value == product_id)
            order = get_object_or_404(
                PaymentOrder.objects.select_related("plan"),
                pk=order_id,
                user=request.user,
                product_type=PaymentOrder.ProductType.SUBSCRIPTION,
                payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
                plan__period=period,
            )

        subscription = _verify_and_activate(
            order, request.user, product_id, token, verified=verified
        )
        return Response({
            "restored": True,
            "active": subscription.starts_at <= timezone.now() < subscription.ends_at,
            "plan": subscription.plan.title,
            "ends_at": subscription.ends_at,
        })

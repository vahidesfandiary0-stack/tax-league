import hashlib
import json
import os
from datetime import datetime, timezone as datetime_timezone
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, quote
from urllib.request import Request, urlopen

from django.core.cache import cache
from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.utils import timezone

from apps.payments.models import BazaarSubscriptionPurchase, PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription


BAZAAR_SKU_PERIODS = {
    "raqtiva_monthly": SubscriptionPlan.Period.MONTHLY,
    "raqtiva_quarterly": SubscriptionPlan.Period.QUARTERLY,
    "raqtiva_annual": SubscriptionPlan.Period.ANNUAL,
}
DEFAULT_PACKAGE_NAME = "ir.raqtiva.tax_league"
TOKEN_CACHE_KEY = "cafebazaar:developer:access-token"


def _bazaar_setting(name, default=""):
    return os.environ.get(name, default).strip()


def _api_base():
    base = _bazaar_setting(
        "BAZAAR_API_BASE_URL", "https://pardakht.cafebazaar.ir"
    ).rstrip("/")
    if not base.startswith("https://"):
        raise ValidationError("نشانی API کافه‌بازار باید HTTPS باشد.")
    return base


def _request_json(url, *, data=None, headers=None):
    request = Request(
        url,
        data=data,
        headers=headers or {},
        method="POST" if data is not None else "GET",
    )
    try:
        with urlopen(request, timeout=12) as response:
            payload = response.read(1024 * 1024)
    except (HTTPError, URLError, TimeoutError, OSError):
        raise ValidationError("ارتباط امن با سرویس کافه‌بازار برقرار نشد.")
    try:
        result = json.loads(payload.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise ValidationError("پاسخ سرویس کافه‌بازار معتبر نیست.")
    if not isinstance(result, dict):
        raise ValidationError("ساختار پاسخ کافه‌بازار معتبر نیست.")
    if result.get("error"):
        raise ValidationError("کافه‌بازار خرید را تأیید نکرد.")
    return result


def _developer_access_token():
    cached = cache.get(TOKEN_CACHE_KEY)
    if cached:
        return cached

    client_id = _bazaar_setting("BAZAAR_CLIENT_ID")
    client_secret = _bazaar_setting("BAZAAR_CLIENT_SECRET")
    refresh_token = _bazaar_setting("BAZAAR_REFRESH_TOKEN")
    if not all((client_id, client_secret, refresh_token)):
        raise ValidationError(
            "اتصال سروری کافه‌بازار هنوز توسط مدیر پیکربندی نشده است."
        )

    body = urlencode({
        "grant_type": "refresh_token",
        "client_id": client_id,
        "client_secret": client_secret,
        "refresh_token": refresh_token,
    }).encode("utf-8")
    result = _request_json(
        _api_base() + "/devapi/v2/auth/token/",
        data=body,
        headers={"Content-Type": "application/x-www-form-urlencoded"},
    )
    access_token = result.get("access_token")
    if not isinstance(access_token, str) or not access_token:
        raise ValidationError("دریافت مجوز سروری کافه‌بازار ناموفق بود.")
    try:
        expires_in = max(60, int(result.get("expires_in", 3600)) - 60)
    except (TypeError, ValueError):
        expires_in = 300
    cache.set(TOKEN_CACHE_KEY, access_token, timeout=expires_in)
    return access_token


def _verify_subscription_with_bazaar(product_id, purchase_token):
    access_token = _developer_access_token()
    package_name = _bazaar_setting("BAZAAR_PACKAGE_NAME", DEFAULT_PACKAGE_NAME)
    path = (
        "/devapi/v2/api/applications/"
        + quote(package_name, safe="")
        + "/subscriptions/"
        + quote(product_id, safe="")
        + "/purchases/"
        + quote(purchase_token, safe="")
        + "/"
    )
    result = _request_json(
        _api_base() + path + "?" + urlencode({"access_token": access_token})
    )

    try:
        purchased_ms = int(result["initiationTimestampMsec"])
        valid_until_ms = int(result["validUntilTimestampMsec"])
    except (KeyError, TypeError, ValueError):
        raise ValidationError("اطلاعات اعتبار اشتراک از کافه‌بازار کامل نیست.")

    purchased_at = datetime.fromtimestamp(
        purchased_ms / 1000, tz=datetime_timezone.utc
    )
    valid_until = datetime.fromtimestamp(
        valid_until_ms / 1000, tz=datetime_timezone.utc
    )
    if valid_until <= purchased_at:
        raise ValidationError("بازه اعتبار اشتراک کافه‌بازار معتبر نیست.")
    return {
        "purchased_at": purchased_at,
        "valid_until": valid_until,
        "auto_renewing": bool(result.get("autoRenewing", False)),
    }


def _refresh_existing_purchase(existing, user, product_id, verified):
    if existing.order.user_id != user.pk:
        raise ValidationError("این خرید قبلاً به حساب دیگری متصل شده است.")
    if existing.product_id != product_id:
        raise ValidationError("شناسه طرح این خرید با سابقه ثبت‌شده مطابقت ندارد.")
    with transaction.atomic():
        purchase = BazaarSubscriptionPurchase.objects.select_for_update().select_related(
            "order", "order__user", "order__plan"
        ).get(pk=existing.pk)
        if purchase.order.user_id != user.pk:
            raise ValidationError("این خرید قبلاً به حساب دیگری متصل شده است.")
        purchase.valid_until = verified["valid_until"]
        purchase.auto_renewing = verified["auto_renewing"]
        purchase.verified_at = timezone.now()
        purchase.save(update_fields=[
            "valid_until", "auto_renewing", "verified_at"
        ])
        subscription = UserSubscription.objects.select_for_update().filter(
            source_order=purchase.order
        ).first()
        if subscription:
            subscription.ends_at = verified["valid_until"]
            subscription.status = (
                UserSubscription.Status.ACTIVE
                if verified["valid_until"] > timezone.now()
                else UserSubscription.Status.EXPIRED
            )
            subscription.save(update_fields=["ends_at", "status"])
        else:
            if purchase.order.plan_id is None:
                raise ValidationError("سفارش خرید ثبت‌شده، طرح اشتراک معتبری ندارد.")
            UserSubscription.objects.create(
                user=purchase.order.user,
                plan=purchase.order.plan,
                starts_at=purchase.purchased_at,
                ends_at=verified["valid_until"],
                status=(
                    UserSubscription.Status.ACTIVE
                    if verified["valid_until"] > timezone.now()
                    else UserSubscription.Status.EXPIRED
                ),
                source_order=purchase.order,
            )
        return purchase


def verify_and_activate_bazaar_subscription(user, product_id, purchase_token):
    """Verify with Bazaar's developer API, then grant/refresh the matching plan."""
    if not isinstance(product_id, str) or product_id not in BAZAAR_SKU_PERIODS:
        raise ValidationError("شناسه طرح اشتراک کافه‌بازار معتبر نیست.")
    if not isinstance(purchase_token, str) or not purchase_token.strip():
        raise ValidationError("شناسه خرید کافه‌بازار الزامی است.")
    purchase_token = purchase_token.strip()
    if len(purchase_token) > 4096:
        raise ValidationError("شناسه خرید کافه‌بازار معتبر نیست.")
    token_hash = hashlib.sha256(purchase_token.encode("utf-8")).hexdigest()

    existing = BazaarSubscriptionPurchase.objects.select_related(
        "order", "order__plan", "order__user"
    ).filter(purchase_token_hash=token_hash).first()
    if existing and existing.order.user_id != user.pk:
        raise ValidationError("این خرید قبلاً به حساب دیگری متصل شده است.")

    # Re-query Bazaar even for an already-known token: renewal may extend its
    # authoritative expiry while keeping the same subscription token.
    verified = _verify_subscription_with_bazaar(product_id, purchase_token)
    if existing:
        return _refresh_existing_purchase(existing, user, product_id, verified), False
    if verified["valid_until"] <= timezone.now():
        raise ValidationError("اشتراک تأییدشده در کافه‌بازار منقضی شده است.")

    plan = SubscriptionPlan.objects.filter(
        period=BAZAAR_SKU_PERIODS[product_id], is_active=True
    ).first()
    if plan is None:
        raise ValidationError("طرح متناظر این اشتراک در سامانه فعال نیست.")

    try:
        with transaction.atomic():
            type(user).objects.select_for_update().get(pk=user.pk)
            # Recheck after acquiring the account lock for idempotent restore calls.
            existing = BazaarSubscriptionPurchase.objects.select_related(
                "order", "order__plan", "order__user"
            ).filter(purchase_token_hash=token_hash).first()
            if existing:
                return _refresh_existing_purchase(
                    existing, user, product_id, verified
                ), False

            order = PaymentOrder.objects.create(
                user=user,
                product_type=PaymentOrder.ProductType.SUBSCRIPTION,
                payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
                plan=plan,
                amount_irr=plan.price_irr,
                plan_duration_days_snapshot=plan.duration_days,
                status=PaymentOrder.Status.APPROVED,
                review_note="تأیید سروری کافه‌بازار",
                reviewed_at=timezone.now(),
            )
            UserSubscription.objects.create(
                user=user,
                plan=plan,
                starts_at=verified["purchased_at"],
                ends_at=verified["valid_until"],
                status=(
                    UserSubscription.Status.ACTIVE
                    if verified["valid_until"] > timezone.now()
                    else UserSubscription.Status.EXPIRED
                ),
                source_order=order,
            )
            purchase = BazaarSubscriptionPurchase.objects.create(
                order=order,
                product_id=product_id,
                purchase_token_hash=token_hash,
                purchased_at=verified["purchased_at"],
                valid_until=verified["valid_until"],
                auto_renewing=verified["auto_renewing"],
                verified_at=timezone.now(),
            )
            return purchase, True
    except IntegrityError:
        # A concurrent restore/verify may have won the unique-token race.
        existing = BazaarSubscriptionPurchase.objects.select_related(
            "order", "order__plan", "order__user"
        ).filter(purchase_token_hash=token_hash).first()
        if existing and existing.order.user_id == user.pk:
            return _refresh_existing_purchase(existing, user, product_id, verified), False
        raise ValidationError("این شناسه خرید قبلاً ثبت شده یا قابل اتصال نیست.")

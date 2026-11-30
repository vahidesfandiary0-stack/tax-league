import json
import time
from urllib.error import HTTPError, URLError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen

from django.conf import settings
from django.core.cache import cache
from django.utils import timezone


class BazaarConfigurationError(Exception):
    pass


class BazaarVerificationError(Exception):
    pass


def _request_json(url, data=None):
    headers = {"Accept": "application/json"}
    body = None
    if data is not None:
        body = urlencode(data).encode("utf-8")
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    try:
        with urlopen(Request(url, data=body, headers=headers), timeout=12) as response:
            payload = response.read(131072).decode("utf-8")
            result = json.loads(payload)
            if not isinstance(result, dict):
                raise ValueError("Invalid JSON response shape")
            return result
    except HTTPError as exc:
        # Do not return upstream response bodies (or any echoed token data) to clients.
        raise BazaarVerificationError(
            f"سرویس کافه‌بازار درخواست را نپذیرفت (HTTP {exc.code})."
        ) from exc
    except (URLError, TimeoutError, ValueError, UnicodeDecodeError) as exc:
        raise BazaarVerificationError("ارتباط امن با سرویس تأیید کافه‌بازار برقرار نشد.") from exc


def _config():
    names = (
        "BAZAAR_CLIENT_ID",
        "BAZAAR_CLIENT_SECRET",
        "BAZAAR_REFRESH_TOKEN",
        "BAZAAR_PACKAGE_NAME",
    )
    values = {name: getattr(settings, name, "") for name in names}
    if any(not isinstance(value, str) or not value.strip() for value in values.values()):
        raise BazaarConfigurationError(
            "تنظیمات اتصال توسعه‌دهنده کافه‌بازار روی سرور کامل نیست."
        )
    return values


def _access_token(config):
    cached = cache.get("raqtiva_bazaar_access_token")
    if cached:
        return cached
    result = _request_json(
        "https://pardakht.cafebazaar.ir/devapi/v2/auth/token/",
        {
            "grant_type": "refresh_token",
            "client_id": config["BAZAAR_CLIENT_ID"],
            "client_secret": config["BAZAAR_CLIENT_SECRET"],
            "refresh_token": config["BAZAAR_REFRESH_TOKEN"],
        },
    )
    token = result.get("access_token")
    if not isinstance(token, str) or not token:
        raise BazaarVerificationError("کافه‌بازار توکن دسترسی معتبر برنگرداند.")
    try:
        ttl = max(60, int(result.get("expires_in", 3600)) - 60)
    except (TypeError, ValueError):
        ttl = 3540
    cache.set("raqtiva_bazaar_access_token", token, timeout=ttl)
    return token


def ensure_bazaar_ready():
    config = _config()
    _access_token(config)


def verify_bazaar_subscription(product_id, purchase_token):
    if not isinstance(product_id, str) or not product_id:
        raise BazaarVerificationError("شناسه محصول کافه‌بازار معتبر نیست.")
    if not isinstance(purchase_token, str) or not purchase_token.strip() or len(purchase_token) > 4096:
        raise BazaarVerificationError("توکن خرید معتبر نیست.")

    config = _config()
    access_token = _access_token(config)
    url = (
        "https://pardakht.cafebazaar.ir/devapi/v2/api/applications/"
        f"{quote(config['BAZAAR_PACKAGE_NAME'], safe='')}/subscriptions/"
        f"{quote(product_id, safe='')}/purchases/{quote(purchase_token, safe='')}/"
        f"?{urlencode({'access_token': access_token})}"
    )
    result = _request_json(url)
    try:
        payment_state = int(result.get("paymentState", -1))
        purchased_ms = int(result.get("startTimeMillis", result.get("purchaseTimeMillis", 0)))
        expiry_ms = int(result.get("expiryTimeMillis", 0))
    except (TypeError, ValueError) as exc:
        raise BazaarVerificationError("پاسخ تأیید کافه‌بازار ساختار معتبر ندارد.") from exc

    now_ms = int(time.time() * 1000)
    if payment_state != 1:
        raise BazaarVerificationError("وضعیت پرداخت اشتراک در کافه‌بازار نهایی و معتبر نیست.")
    if purchased_ms <= 0 or purchased_ms > now_ms + 300000:
        raise BazaarVerificationError("زمان خرید تأییدشده در پاسخ کافه‌بازار معتبر نیست.")
    if expiry_ms <= now_ms or expiry_ms <= purchased_ms:
        raise BazaarVerificationError("اعتبار اشتراک تأییدشده در کافه‌بازار پایان یافته یا نامعتبر است.")

    linked_token = result.get("linkedPurchaseToken")
    if linked_token is not None and not isinstance(linked_token, str):
        raise BazaarVerificationError("توکن پیوندی خرید کافه‌بازار معتبر نیست.")
    developer_payload = result.get("developerPayload", "")
    if not isinstance(developer_payload, str):
        raise BazaarVerificationError("شناسه پیوند سفارش در پاسخ کافه‌بازار معتبر نیست.")

    return {
        "purchased_at": timezone.datetime.fromtimestamp(
            purchased_ms / 1000, tz=timezone.get_current_timezone()
        ),
        "expires_at": timezone.datetime.fromtimestamp(
            expiry_ms / 1000, tz=timezone.get_current_timezone()
        ),
        "auto_renewing": bool(result.get("autoRenewing", False)),
        "bazaar_order_id": str(result.get("orderId", ""))[:160],
        "linked_purchase_token": linked_token or "",
        "developer_payload": developer_payload,
    }

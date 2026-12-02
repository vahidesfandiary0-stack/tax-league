import hashlib
import hmac
import re

from django.conf import settings
from rest_framework.throttling import ScopedRateThrottle


class PhoneNumberScopedRateThrottle(ScopedRateThrottle):
    """Apply a scoped throttle to a normalized phone number without storing the number in cache keys."""

    def get_cache_key(self, request, view):
        if not getattr(view, "throttle_scope", None):
            return None

        self.scope = view.throttle_scope
        data = getattr(request, "data", {})
        phone = data.get("phone_number") if hasattr(data, "get") else None
        if not phone:
            return super().get_cache_key(request, view)

        normalized = re.sub(r"[\\s()-]", "", str(phone))
        digest = hmac.new(
            settings.SECRET_KEY.encode("utf-8"),
            normalized.encode("utf-8"),
            hashlib.sha256,
        ).hexdigest()
        ident = f"phone-{digest}"
        return self.cache_format % {"scope": self.scope, "ident": ident}

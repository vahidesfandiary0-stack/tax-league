from types import SimpleNamespace

from rest_framework.request import Request
from rest_framework.test import APIRequestFactory

from apps.accounts.throttles import PhoneNumberScopedRateThrottle


def _cache_key(phone):
    raw = APIRequestFactory().post(
        "/api/v1/auth/request-otp/",
        {"phone_number": phone},
        format="json",
    )
    request = Request(raw)
    throttle = PhoneNumberScopedRateThrottle()
    throttle.scope = "otp_phone_request"
    return throttle.get_cache_key(
        request,
        SimpleNamespace(throttle_scope="otp_phone_request"),
    )


def test_phone_throttle_key_normalizes_same_number():
    assert _cache_key("+98 912-123-4567") == _cache_key("+989121234567")


def test_phone_throttle_key_isolated_by_phone_and_does_not_expose_number():
    first = _cache_key("+989121234567")
    second = _cache_key("+989121234568")
    assert first != second
    assert "+989121234567" not in first
    assert "9121234567" not in first

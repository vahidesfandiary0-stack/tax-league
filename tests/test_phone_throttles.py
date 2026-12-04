from types import SimpleNamespace

from apps.accounts.throttles import PhoneNumberScopedRateThrottle


def _cache_key(phone):
    request = SimpleNamespace(data={"phone_number": phone})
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

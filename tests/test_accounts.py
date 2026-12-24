import pytest
from django.contrib.auth import get_user_model
from rest_framework.test import APIClient

from apps.accounts.models import OTPChallenge
from apps.accounts.otp import issue_challenge, verify_challenge


@pytest.mark.django_db
def test_otp_challenge_is_single_use():
    phone = "+989121234567"
    challenge, code = issue_challenge(phone)
    assert verify_challenge(phone, code) is True
    assert verify_challenge(phone, code) is False
    challenge.refresh_from_db()
    assert challenge.consumed_at is not None


@pytest.mark.django_db
def test_otp_rejects_wrong_code_and_counts_attempt():
    phone = "+989121234568"
    challenge, code = issue_challenge(phone)
    assert verify_challenge(phone, "000000" if code != "000000" else "000001") is False
    challenge.refresh_from_db()
    assert challenge.attempts == 1
    assert challenge.consumed_at is None


@pytest.mark.django_db
def test_request_otp_reports_provider_not_configured_without_leaking_code():
    response = APIClient().post(
        "/api/v1/auth/request-otp/",
        {"phone_number": "+989121234569"},
        format="json",
    )
    assert response.status_code == 503
    assert "code" not in response.data
    challenge = OTPChallenge.objects.get(phone_number="+989121234569")
    assert challenge.consumed_at is not None


@pytest.mark.django_db
def test_verify_otp_creates_user_and_token():
    phone = "+989121234570"
    challenge, code = issue_challenge(phone)
    response = APIClient().post(
        "/api/v1/auth/verify-otp/",
        {
            "phone_number": phone,
            "code": code,
            "province": "خوزستان",
            "city": "اهواز",
        },
        format="json",
    )
    assert response.status_code == 200
    assert response.data["token"]
    assert get_user_model().objects.filter(phone_number=phone).exists()


@pytest.mark.django_db
def test_authenticated_profile_endpoints_return_stable_user_id():
    user = get_user_model().objects.create_user(
        phone_number="+989121234571",
        display_name="کاربر آزمایشی",
    )
    client = APIClient()
    client.force_authenticate(user=user)

    name_response = client.get("/api/v1/auth/profile/name/")
    location_response = client.get("/api/v1/auth/profile/location/")

    assert name_response.status_code == 200
    assert location_response.status_code == 200
    assert name_response.data["id"] == user.pk
    assert location_response.data["id"] == user.pk


@pytest.mark.django_db
def test_tax_audit_progress_is_private_and_revision_checked():
    user_a = get_user_model().objects.create_user(phone_number="+989121234572")
    user_b = get_user_model().objects.create_user(phone_number="+989121234573")
    client_a = APIClient()
    client_a.force_authenticate(user=user_a)
    client_b = APIClient()
    client_b.force_authenticate(user=user_b)
    url = "/api/v1/auth/games/tax-audit-progress/"

    initial = client_a.get(url)
    assert initial.status_code == 200
    assert initial.data["revision"] == 1
    assert initial.data["payload"] == {}

    saved = client_a.put(
        url,
        {"revision": 1, "payload": {"caseProgress": {"case-a": {"started": True}}}},
        format="json",
    )
    assert saved.status_code == 200
    assert saved.data["revision"] == 2

    conflict = client_a.put(
        url,
        {"revision": 1, "payload": {"caseProgress": {"case-a": {"completed": True}}}},
        format="json",
    )
    assert conflict.status_code == 409

    other_account = client_b.get(url)
    assert other_account.status_code == 200
    assert other_account.data["payload"] == {}


@pytest.mark.django_db
def test_tax_audit_progress_rejects_unauthenticated_and_invalid_payload():
    client = APIClient()
    url = "/api/v1/auth/games/tax-audit-progress/"
    assert client.get(url).status_code == 401

    user = get_user_model().objects.create_user(phone_number="+989121234574")
    client.force_authenticate(user=user)
    assert client.put(
        url, {"revision": 1, "payload": ["not", "an", "object"]}, format="json"
    ).status_code == 400
    assert client.put(
        url, {"revision": 1, "payload": {"large": "x" * 270000}}, format="json"
    ).status_code == 413
    assert client.put(
        url, {"revision": True, "payload": {}}, format="json"
    ).status_code == 400
    # Send a raw non-standard JSON constant: the test client's JSON renderer
    # correctly refuses NaN before it can reach the API endpoint.
    assert client.put(
        url,
        data='{"revision":1,"payload":{"invalid":NaN}}',
        content_type="application/json",
    ).status_code == 400

from datetime import timedelta
from unittest.mock import patch

import pytest
from django.contrib.auth import get_user_model
from django.contrib.admin.sites import AdminSite
from django.contrib.messages.storage.fallback import FallbackStorage
from django.test import RequestFactory
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.admin import UserAdmin
from apps.exams.models import Exam, ExamAttempt
from apps.league.models import LeagueScoreEntry, LeagueSeason


def make_city_user(phone, *, province="خوزستان", city="اهواز",
                   province_verified=True, city_verified=True):
    return get_user_model().objects.create_user(
        phone_number=phone,
        display_name=phone,
        province=province,
        province_verified=province_verified,
        city=city,
        city_verified=city_verified,
    )


def add_official_score(user, season, score):
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون شبانه رسمی",
        kind=Exam.Kind.NIGHT,
        duration_minutes=30,
        max_attempts=1,
        counts_for_league=True,
        starts_at=now - timedelta(minutes=20),
        ends_at=now + timedelta(minutes=20),
    )
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=10),
        deadline_at=now + timedelta(minutes=20),
        submitted_at=now,
        score=score,
        correct_count=score,
        wrong_count=0,
        blank_count=0,
    )
    return LeagueScoreEntry.objects.create(
        season=season,
        attempt=attempt,
        user=user,
        score=score,
        correct_count=score,
        wrong_count=0,
        elapsed_seconds=300,
    )


@pytest.mark.django_db
def test_city_leaderboard_requires_both_verifications_and_scopes_city_to_province():
    now = timezone.now()
    season = LeagueSeason.objects.create(
        title="فصل شهر",
        starts_at=now - timedelta(days=1),
        ends_at=now + timedelta(days=1),
        status=LeagueSeason.Status.ACTIVE,
    )
    eligible = make_city_user("09120000101")
    unverified_city = make_city_user("09120000102", city_verified=False)
    other_province = make_city_user("09120000103", province="فارس", city="اهواز")
    unverified_province = make_city_user(
        "09120000104", province_verified=False, city_verified=True
    )
    for index, user in enumerate(
        [eligible, unverified_city, other_province, unverified_province], start=10
    ):
        add_official_score(user, season, index)

    client = APIClient()
    client.force_authenticate(user=eligible)
    response = client.get("/api/v1/league/city-leaderboard/?limit=20")

    assert response.status_code == 200
    assert response.data["verified"] is True
    assert response.data["province"] == "خوزستان"
    assert response.data["city"] == "اهواز"
    assert [row["display_name"] for row in response.data["results"]] == ["09120000101"]


@pytest.mark.django_db
def test_city_leaderboard_is_hidden_until_city_and_province_are_verified():
    user = make_city_user(
        "09120000105", province_verified=True, city_verified=False
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.get("/api/v1/league/city-leaderboard/")

    assert response.status_code == 200
    assert response.data["verified"] is False
    assert response.data["results"] == []


@pytest.mark.django_db
def test_profile_location_cannot_be_changed():
    user = make_city_user("09120000106")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.patch(
        "/api/v1/auth/profile/location/",
        {"province": "خوزستان", "city": "دزفول"},
        format="json",
    )
    assert response.status_code == 403
    user.refresh_from_db()
    assert user.province == "خوزستان"
    assert user.city == "اهواز"
    assert user.province_verified is True
    assert user.city_verified is True



@pytest.mark.django_db
def test_otp_signup_confirms_valid_location_automatically():
    client = APIClient()
    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {
                "phone_number": "09120000991",
                "code": "123456",
                "province": "خوزستان",
                "city": "اهواز",
            },
            format="json",
        )
    assert response.status_code == 200
    user = get_user_model().objects.get(phone_number="09120000991")
    assert user.province == "خوزستان"
    assert user.city == "اهواز"
    assert user.province_verified is True
    assert user.city_verified is True



@pytest.mark.django_db
def test_new_account_requires_province_and_city():
    client = APIClient()
    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {"phone_number": "09120000990", "code": "123456"},
            format="json",
        )
    assert response.status_code == 400
    assert not get_user_model().objects.filter(
        phone_number="09120000990"
    ).exists()


@pytest.mark.django_db
def test_existing_admin_can_sign_in_without_location():
    user_model = get_user_model()
    admin = user_model.objects.create_superuser(
        phone_number="09120000989", password="test-password"
    )
    client = APIClient()
    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {"phone_number": admin.phone_number, "code": "123456"},
            format="json",
        )
    assert response.status_code == 200
    admin.refresh_from_db()
    assert admin.is_staff is True
    assert admin.is_superuser is True
    assert admin.province == ""
    assert admin.city == ""


@pytest.mark.django_db
def test_existing_user_can_sign_in_without_changing_verified_location():
    user = make_city_user("09120000992")
    client = APIClient()
    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {"phone_number": user.phone_number, "code": "123456"},
            format="json",
        )
    assert response.status_code == 200
    user.refresh_from_db()
    assert user.province == "خوزستان"
    assert user.city == "اهواز"
    assert user.province_verified is True
    assert user.city_verified is True


@pytest.mark.django_db
def test_legacy_user_with_only_city_can_complete_matching_province():
    user = get_user_model().objects.create_user(
        phone_number="09120000981",
        display_name="legacy-city-only",
        city="اهواز",
    )
    client = APIClient()

    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {
                "phone_number": user.phone_number,
                "code": "123456",
                "province": "خوزستان",
                "city": "اهواز",
            },
            format="json",
        )

    assert response.status_code == 200
    user.refresh_from_db()
    assert user.province == "خوزستان"
    assert user.city == "اهواز"
    assert user.province_verified is True
    assert user.city_verified is True


@pytest.mark.django_db
def test_legacy_user_cannot_replace_existing_city_during_completion():
    user = get_user_model().objects.create_user(
        phone_number="09120000982",
        display_name="legacy-city-only",
        city="اهواز",
    )
    client = APIClient()

    with patch("apps.accounts.views.verify_challenge", return_value=True):
        response = client.post(
            "/api/v1/auth/verify-otp/",
            {
                "phone_number": user.phone_number,
                "code": "123456",
                "province": "خوزستان",
                "city": "دزفول",
            },
            format="json",
        )

    assert response.status_code == 400
    user.refresh_from_db()
    assert user.province == ""
    assert user.city == "اهواز"
    assert user.city_verified is False


@pytest.mark.django_db
def test_admin_approval_records_actor_and_timestamp_and_resets_on_location_change():
    user_model = get_user_model()
    actor = user_model.objects.create_superuser(
        phone_number="09120000994", password="test-password"
    )
    user = make_city_user(
        "09120000995", province_verified=False, city_verified=False
    )
    request = RequestFactory().post("/admin/accounts/user/")
    request.user = actor
    request.session = {}
    request._messages = FallbackStorage(request)
    model_admin = UserAdmin(user_model, AdminSite())

    user.province_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.province_verified_at is not None
    assert user.province_verified_by_id == actor.pk

    user.city_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.city_verified_at is not None
    assert user.city_verified_by_id == actor.pk

    user.city = "دزفول"
    user.city_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.city_verified is False
    assert user.city_verified_at is None
    assert user.city_verified_by_id is None


@pytest.mark.django_db
def test_admin_backfills_missing_approval_audit_for_legacy_verified_user():
    user_model = get_user_model()
    actor = user_model.objects.create_superuser(
        phone_number="09120000996", password="test-password"
    )
    user = make_city_user("09120000997")
    request = RequestFactory().post("/admin/accounts/user/")
    request.user = actor
    request.session = {}
    request._messages = FallbackStorage(request)
    model_admin = UserAdmin(user_model, AdminSite())

    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()

    assert user.province_verified_at is not None
    assert user.province_verified_by_id == actor.pk
    assert user.city_verified_at is not None
    assert user.city_verified_by_id == actor.pk

@pytest.mark.django_db
def test_invalid_otp_does_not_disclose_existing_account_location():
    existing = make_city_user("09120000881")
    client = APIClient()

    with patch("apps.accounts.views.verify_challenge", return_value=False) as verify:
        existing_response = client.post(
            "/api/v1/auth/verify-otp/",
            {
                "phone_number": existing.phone_number,
                "code": "000000",
                "province": "فارس",
                "city": "شیراز",
            },
            format="json",
        )
        new_response = client.post(
            "/api/v1/auth/verify-otp/",
            {
                "phone_number": "09120000882",
                "code": "000000",
                "province": "فارس",
                "city": "شیراز",
            },
            format="json",
        )

    assert verify.call_count == 2
    assert existing_response.status_code == 400
    assert new_response.status_code == 400
    assert existing_response.data == new_response.data
    assert existing_response.data["detail"] == "کد نامعتبر یا منقضی شده است."
    existing.refresh_from_db()
    assert existing.province == "خوزستان"
    assert existing.city == "اهواز"
    assert not get_user_model().objects.filter(
        phone_number="09120000882"
    ).exists()

@pytest.mark.django_db
def test_locations_api_returns_all_provinces():
    response = APIClient().get("/api/v1/auth/locations/")

    assert response.status_code == 200
    assert len(response.data["provinces"]) == 31
    assert response.data["cities"] == []


@pytest.mark.django_db
def test_locations_api_returns_cities_for_valid_province():
    response = APIClient().get(
        "/api/v1/auth/locations/", {"province": "خوزستان"}
    )

    assert response.status_code == 200
    assert response.data["provinces"]
    assert "اهواز" in response.data["cities"]
    assert len(response.data["cities"]) > 0


@pytest.mark.django_db
def test_locations_api_rejects_unknown_province():
    response = APIClient().get(
        "/api/v1/auth/locations/", {"province": "استان نامعتبر"}
    )

    assert response.status_code == 400
    assert "detail" in response.data



@pytest.mark.django_db
def test_admin_can_verify_changed_city_in_same_save_and_city_board_includes_user():
    from types import SimpleNamespace

    user_model = get_user_model()
    actor = user_model.objects.create_superuser(
        phone_number="09120000771", password="test-password"
    )
    user = make_city_user("09120000772")
    request = RequestFactory().post("/admin/accounts/user/")
    request.user = actor
    request.session = {}
    request._messages = FallbackStorage(request)
    model_admin = UserAdmin(user_model, AdminSite())

    user.city = "دزفول"
    user.city_verified = True
    form = SimpleNamespace(changed_data=["city", "city_verified"])
    model_admin.save_model(request, user, form, True)

    user.refresh_from_db()
    assert user.city == "دزفول"
    assert user.city_verified is True
    assert user.city_verified_at is not None
    assert user.city_verified_by_id == actor.pk

    season = LeagueSeason.objects.create(
        title="فصل رتبه‌بندی شهر پس از تأیید مدیر",
        starts_at=timezone.now() - timedelta(days=1),
        ends_at=timezone.now() + timedelta(days=1),
        status=LeagueSeason.Status.ACTIVE,
    )
    add_official_score(user, season, 37)

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/league/city-leaderboard/?limit=10")

    assert response.status_code == 200
    assert response.data["verified"] is True
    assert response.data["city"] == "دزفول"
    assert len(response.data["results"]) == 1
    assert response.data["results"][0]["display_name"] == user.display_name
    assert response.data["results"][0]["rank"] == 1

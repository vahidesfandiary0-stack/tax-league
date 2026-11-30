from datetime import timedelta
from unittest.mock import patch

import pytest
from django.contrib.admin.sites import AdminSite
from django.contrib.auth import get_user_model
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


def make_season():
    now = timezone.now()
    return LeagueSeason.objects.create(
        title="فصل رتبه‌بندی شهری",
        starts_at=now - timedelta(days=2),
        ends_at=now + timedelta(days=2),
        status=LeagueSeason.Status.ACTIVE,
    )


def add_score(user, season, score, *, kind=Exam.Kind.NIGHT,
              requires_purchase=False, price_irr=0):
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون رسمی شهر",
        kind=kind,
        duration_minutes=30,
        max_attempts=1,
        counts_for_league=True,
        requires_purchase=requires_purchase,
        price_irr=price_irr,
        starts_at=now - timedelta(minutes=30),
        ends_at=now + timedelta(minutes=30),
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
def test_city_leaderboard_scopes_to_same_verified_city_and_province_and_official_free_night():
    season = make_season()
    first = make_city_user("09120000101")
    second = make_city_user("09120000102")
    unverified_city = make_city_user("09120000103", city_verified=False)
    other_city = make_city_user("09120000104", city="دزفول")
    other_province = make_city_user("09120000105", province="فارس", city="اهواز")
    for score, user in enumerate(
        [first, second, unverified_city, other_city, other_province], start=20
    ):
        add_score(user, season, score)

    paid = make_city_user("09120000106")
    add_score(paid, season, 99, requires_purchase=True, price_irr=50000)
    mock = make_city_user("09120000107")
    add_score(mock, season, 98, kind=Exam.Kind.MOCK)

    client = APIClient()
    client.force_authenticate(user=first)
    response = client.get("/api/v1/league/city-leaderboard/?limit=20")

    assert response.status_code == 200
    assert response.data["verified"] is True
    assert response.data["province"] == "خوزستان"
    assert response.data["city"] == "اهواز"
    assert [row["display_name"] for row in response.data["results"]] == [
        "09120000102", "09120000101"
    ]


@pytest.mark.django_db
@pytest.mark.parametrize(
    ("phone", "province_verified", "city_verified"),
    [
        ("09120000108", True, False),
        ("09120000119", False, True),
    ],
)
def test_city_leaderboard_is_hidden_until_both_locations_are_verified(
    phone, province_verified, city_verified
):
    user = make_city_user(
        phone,
        province_verified=province_verified,
        city_verified=city_verified,
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.get("/api/v1/league/city-leaderboard/")

    assert response.status_code == 200
    assert response.data["verified"] is False
    assert response.data["province_verified"] is province_verified
    assert response.data["city_verified"] is city_verified
    assert response.data["results"] == []


@pytest.mark.django_db
def test_city_leaderboard_requires_authentication_and_validates_limit():
    user = make_city_user("09120000109")
    anonymous = APIClient().get("/api/v1/league/city-leaderboard/")
    assert anonymous.status_code in (401, 403)

    client = APIClient()
    client.force_authenticate(user=user)
    assert client.get("/api/v1/league/city-leaderboard/?limit=0").status_code == 400
    assert client.get("/api/v1/league/city-leaderboard/?limit=bad").status_code == 400


@pytest.mark.django_db
def test_profile_city_change_resets_city_approval_but_preserves_verified_province():
    user = make_city_user("09120000110")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.patch(
        "/api/v1/auth/profile/location/",
        {"province": "خوزستان", "city": "دزفول"},
        format="json",
    )
    assert response.status_code == 200
    user.refresh_from_db()
    assert user.province_verified is True
    assert user.city == "دزفول"
    assert user.city_verified is False
    assert user.city_verified_at is None
    assert user.city_verified_by_id is None


@pytest.mark.django_db
def test_profile_province_change_resets_both_approvals_and_requires_city():
    user = make_city_user("09120000111")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.patch(
        "/api/v1/auth/profile/location/",
        {"province": "فارس", "city": "شیراز"},
        format="json",
    )
    assert response.status_code == 200
    user.refresh_from_db()
    assert user.province == "فارس"
    assert user.city == "شیراز"
    assert user.province_verified is False
    assert user.city_verified is False
    assert user.province_verified_at is None
    assert user.province_verified_by_id is None


@pytest.mark.django_db
def test_profile_location_rejects_empty_city_and_province():
    user = make_city_user("09120000112")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.patch(
        "/api/v1/auth/profile/location/",
        {"province": " ", "city": ""},
        format="json",
    )
    assert response.status_code == 400


@pytest.mark.django_db
def test_admin_approval_records_actor_and_timestamp_and_resets_after_location_change():
    user_model = get_user_model()
    manager = user_model.objects.create_superuser(
        phone_number="09120000113", password="test-password"
    )
    user = make_city_user(
        "09120000114", province_verified=False, city_verified=False
    )
    request = RequestFactory().post("/admin/accounts/user/")
    request.user = manager
    request.session = {}
    request._messages = FallbackStorage(request)
    model_admin = UserAdmin(user_model, AdminSite())

    user.province_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.province_verified_at is not None
    assert user.province_verified_by_id == manager.pk

    user.city_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.city_verified_at is not None
    assert user.city_verified_by_id == manager.pk

    user.city = "دزفول"
    user.city_verified = True
    model_admin.save_model(request, user, None, True)
    user.refresh_from_db()
    assert user.city_verified is False
    assert user.city_verified_at is None
    assert user.city_verified_by_id is None
    assert user.province_verified is True


@pytest.mark.django_db
def test_my_league_stats_exposes_city_rank_only_after_verification():
    season = make_season()
    first = make_city_user("09120000115")
    second = make_city_user("09120000116")
    add_score(first, season, 40)
    add_score(second, season, 30)

    client = APIClient()
    client.force_authenticate(user=second)
    response = client.get("/api/v1/league/me/")

    assert response.status_code == 200
    assert response.data["city_rank"] == 2

    second.city_verified = False
    second.save(update_fields=["city_verified"])
    response = client.get("/api/v1/league/me/")
    assert response.data["city_rank"] is None


@pytest.mark.django_db
def test_admin_records_audit_for_legacy_verified_province_without_history():
    user_model = get_user_model()
    manager = user_model.objects.create_superuser(
        phone_number="09120000117", password="test-password"
    )
    user = make_city_user(
        "09120000118", province_verified=True, city_verified=False
    )
    assert user.province_verified_at is None
    request = RequestFactory().post("/admin/accounts/user/")
    request.user = manager
    request.session = {}
    request._messages = FallbackStorage(request)

    UserAdmin(user_model, AdminSite()).save_model(
        request, user, None, True
    )
    user.refresh_from_db()

    assert user.province_verified_at is not None
    assert user.province_verified_by_id == manager.pk

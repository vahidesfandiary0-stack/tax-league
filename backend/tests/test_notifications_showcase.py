from datetime import timedelta

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.models import User
from apps.notifications.models import ShowcaseSlide


@pytest.mark.django_db
def test_showcase_endpoint_requires_authentication():
    response = APIClient().get("/api/v1/notifications/showcase/")
    assert response.status_code in (401, 403)


@pytest.mark.django_db
def test_showcase_shows_founder_first_and_hides_countdown_without_exam():
    ShowcaseSlide.objects.all().delete()
    user = User.objects.create_user(phone_number="09120000001")
    founder = ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.FOUNDER,
        title="بنیانگذار: وحید اسفندیاری نژاد",
        body="حسابرس ارشد مالیاتی استان خوزستان",
        sort_order=0,
    )
    logo = ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.LOGO,
        title="لوگوی لیگ",
        sort_order=1,
    )
    ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN,
        title="شمارش معکوس",
        sort_order=2,
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/notifications/showcase/")

    assert response.status_code == 200
    assert [item["id"] for item in response.data] == [founder.pk, logo.pk]
    assert response.data[0]["title"] == "بنیانگذار: وحید اسفندیاری نژاد"
    assert response.data[0]["body"] == "حسابرس ارشد مالیاتی استان خوزستان"


@pytest.mark.django_db
def test_showcase_returns_countdown_for_first_published_free_night_exam():
    from apps.exams.models import Exam

    ShowcaseSlide.objects.all().delete()
    user = User.objects.create_user(phone_number="09120000002")
    now = timezone.now()
    founder = ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.FOUNDER,
        title="بنیانگذار: وحید اسفندیاری نژاد",
        body="حسابرس ارشد مالیاتی استان خوزستان",
        sort_order=0,
    )
    logo = ShowcaseSlide.objects.create(kind=ShowcaseSlide.Kind.LOGO, sort_order=1)
    countdown = ShowcaseSlide.objects.create(kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN, sort_order=2)
    exam = Exam.objects.create(
        title="اولین آزمون رسمی",
        kind=Exam.Kind.NIGHT,
        duration_minutes=30,
        max_attempts=1,
        starts_at=now + timedelta(hours=1),
        ends_at=now + timedelta(hours=2),
        status=Exam.Status.PUBLISHED,
        counts_for_league=True,
        requires_purchase=False,
        price_irr=0,
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.get("/api/v1/notifications/showcase/")

    assert response.status_code == 200
    assert [item["id"] for item in response.data] == [founder.pk, logo.pk, countdown.pk]
    assert response.data[0]["title"] == "بنیانگذار: وحید اسفندیاری نژاد"
    assert response.data[0]["body"] == "حسابرس ارشد مالیاتی استان خوزستان"
    assert response.data[2]["target_at"] == exam.starts_at
    assert response.data[2]["countdown_phase"] == "starting"


@pytest.mark.django_db
def test_founder_is_an_allowed_first_home_showcase_kind():
    assert "founder" in ShowcaseSlide.Kind.values

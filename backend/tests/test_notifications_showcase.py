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
def test_showcase_returns_only_active_slides_in_schedule():
    ShowcaseSlide.objects.all().delete()
    user = User.objects.create_user(phone_number="09120000001")
    now = timezone.now()
    active = ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.MESSAGE,
        title="پیام فعال",
        body="متن پیام",
        sort_order=3,
        starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(minutes=5),
    )
    ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.ADVERTISEMENT,
        title="غیرفعال",
        is_active=False,
    )
    ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.MESSAGE,
        title="هنوز شروع نشده",
        starts_at=now + timedelta(minutes=5),
    )
    ShowcaseSlide.objects.create(
        kind=ShowcaseSlide.Kind.MESSAGE,
        title="منقضی",
        ends_at=now - timedelta(minutes=1),
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/notifications/showcase/")

    assert response.status_code == 200
    assert [item["id"] for item in response.data] == [active.pk]
    assert response.data[0]["kind"] == ShowcaseSlide.Kind.MESSAGE


@pytest.mark.django_db
def test_founder_is_not_an_allowed_showcase_kind():
    assert "founder" not in ShowcaseSlide.Kind.values

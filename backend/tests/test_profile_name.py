import pytest
from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APIClient


@pytest.mark.django_db
def test_user_can_set_and_change_name_twice_but_not_third_time():
    user = get_user_model().objects.create_user(phone_number="09120000101")
    client = APIClient()
    client.force_authenticate(user=user)
    url = reverse("profile-name")

    first = client.post(url, {"display_name": "علی رضایی"}, format="json")
    assert first.status_code == 200
    assert first.data["display_name_change_count"] == 1
    assert first.data["display_name_changes_remaining"] == 1

    same = client.post(url, {"display_name": "علی رضایی"}, format="json")
    assert same.status_code == 200
    assert same.data["display_name_change_count"] == 1

    second = client.post(url, {"display_name": "علی محمد رضایی"}, format="json")
    assert second.status_code == 200
    assert second.data["display_name_change_count"] == 2
    assert second.data["display_name_locked"] is True

    third = client.post(url, {"display_name": "علی احمدی"}, format="json")
    assert third.status_code == 403
    user.refresh_from_db()
    assert user.display_name == "علی محمد رضایی"
    assert user.display_name_change_count == 2


@pytest.mark.django_db
def test_superuser_can_correct_name_without_consuming_user_quota():
    user = get_user_model().objects.create_superuser(
        phone_number="09120000102",
        password="test-password",
        display_name="مدیر کل",
        display_name_change_count=2,
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        reverse("profile-name"),
        {"display_name": "مدیر ارشد"},
        format="json",
    )

    assert response.status_code == 200
    assert response.data["display_name"] == "مدیر ارشد"
    assert response.data["display_name_change_count"] == 2


@pytest.mark.django_db
def test_name_api_rejects_single_word_and_blank_names():
    user = get_user_model().objects.create_user(phone_number="09120000103")
    client = APIClient()
    client.force_authenticate(user=user)

    for name in ("علی", "   "):
        response = client.post(
            reverse("profile-name"),
            {"display_name": name},
            format="json",
        )
        assert response.status_code == 400

    user.refresh_from_db()
    assert user.display_name == ""
    assert user.display_name_change_count == 0


@pytest.mark.django_db
def test_existing_named_user_starts_with_one_change_used_after_migration():
    user = get_user_model().objects.create_user(
        phone_number="09120000104",
        display_name="کاربر قدیمی",
        display_name_change_count=1,
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        reverse("profile-name"),
        {"display_name": "کاربر قدیمی جدید"},
        format="json",
    )

    assert response.status_code == 200
    assert response.data["display_name_change_count"] == 2

    locked = client.post(
        reverse("profile-name"),
        {"display_name": "نام سوم"},
        format="json",
    )
    assert locked.status_code == 403

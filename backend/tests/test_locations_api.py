import pytest
from django.urls import reverse
from rest_framework.test import APIClient

from apps.accounts.locations import get_cities, get_provinces
from apps.accounts.serializers import VerifyOTPSerializer


@pytest.mark.django_db
def test_locations_endpoint_returns_cities_for_the_selected_province():
    province = get_provinces()[0]
    expected_cities = get_cities(province)

    response = APIClient().get(
        reverse("locations"),
        {"province": province},
        secure=True,
    )

    assert response.status_code == 200
    assert response.data["provinces"] == get_provinces()
    assert response.data["cities"] == expected_cities
    assert expected_cities


@pytest.mark.django_db
def test_locations_endpoint_rejects_unknown_province():
    response = APIClient().get(
        reverse("locations"),
        {"province": "استان نامعتبر"},
        secure=True,
    )

    assert response.status_code == 400


def test_verify_otp_serializer_rejects_city_outside_selected_province():
    province = get_provinces()[0]
    valid_city = get_cities(province)[0]
    other_city = "شهر نامعتبر"

    serializer = VerifyOTPSerializer(data={
        "phone_number": "09121110000",
        "code": "123456",
        "province": province,
        "city": other_city,
    })

    assert not serializer.is_valid()
    assert "city" in serializer.errors
    assert other_city not in get_cities(province)
    assert valid_city in get_cities(province)

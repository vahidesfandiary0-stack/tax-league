from django.urls import reverse
from rest_framework.test import APIClient

from config.api_urls import HealthView


def test_health_endpoint_disables_default_throttles():
    # Keep infrastructure probes independent of user/API rate-limit buckets.
    assert HealthView.throttle_classes == []

    response = APIClient().get(reverse("health"), secure=True)

    assert response.status_code == 200
    assert response.json() == {
        "status": "ok",
        "service": "tax-league-api",
    }

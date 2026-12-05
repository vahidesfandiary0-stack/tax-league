from django.contrib.auth import get_user_model
from rest_framework.test import APITestCase


class SubscriptionPlanCatalogTests(APITestCase):
    def test_default_subscription_plans_are_available_to_authenticated_users(self):
        user = get_user_model().objects.create_user(
            phone_number="09120000001",
        )
        self.client.force_authenticate(user=user)

        response = self.client.get("/api/v1/payments/plans/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            {item["period"] for item in response.data},
            {"monthly", "quarterly", "annual"},
        )
        self.assertEqual(len(response.data), 3)
        self.assertEqual(
            {item["price_irr"] for item in response.data},
            {1_990_000, 4_990_000, 14_990_000},
        )

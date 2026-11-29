from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase
from rest_framework.authtoken.models import Token

User = get_user_model()


class FullNameProfileTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(phone_number="09120009991")
        self.token, _ = Token.objects.get_or_create(user=self.user)
        self.client.credentials(HTTP_AUTHORIZATION=f"Token {self.token.key}")

    def test_profile_reports_incomplete_legacy_account(self):
        response = self.client.get("/api/v1/auth/profile/")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.data["profile_complete"])

    def test_incomplete_user_cannot_access_league_api(self):
        response = self.client.get("/api/v1/league/me/")
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.data["code"], "profile_incomplete")

    def test_incomplete_user_can_only_reach_profile_completion_route(self):
        response = self.client.get("/api/v1/auth/profile/")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.data["profile_complete"])

    def test_profile_requires_both_names(self):
        response = self.client.post(
            "/api/v1/auth/profile/",
            {"first_name": "وحید", "last_name": ""},
            format="json",
        )
        self.assertEqual(response.status_code, 400)
        self.assertFalse(self.user.has_full_name)

    def test_profile_saves_both_names_and_updates_display_name(self):
        response = self.client.post(
            "/api/v1/auth/profile/",
            {"first_name": "وحید", "last_name": "اسفندیاری"},
            format="json",
        )
        self.assertEqual(response.status_code, 200)
        self.user.refresh_from_db()
        self.assertEqual(self.user.first_name, "وحید")
        self.assertEqual(self.user.last_name, "اسفندیاری")
        self.assertEqual(self.user.display_name, "وحید اسفندیاری")
        self.assertTrue(response.data["profile_complete"])\n        access = self.client.get("/api/v1/league/me/")\n        self.assertNotEqual(access.status_code, 401)

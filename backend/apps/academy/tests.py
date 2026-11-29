from datetime import timedelta

from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.models import User
from apps.payments.models import PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription
from .models import AcademyContent


class AcademySubscriptionAccessTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(phone_number="09120000991")
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        self.plan = SubscriptionPlan.objects.create(
            title="اشتراک ماهانه",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )
        self.exclusive = AcademyContent.objects.create(
            slug="tax-trap-basics",
            title="مبانی تله‌شناسی مالیاتی",
            summary="نمونه محتوای آزمایشی",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن اختصاصی آموزشی",
            source_title="منبع رسمی آزمایشی",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=True,
            is_active=True,
        )
        self.free = AcademyContent.objects.create(
            slug="public-tax-basics",
            title="مبانی عمومی مالیات",
            summary="محتوای رایگان",
            category=AcademyContent.Category.FOUNDATIONS,
            body="متن عمومی آموزشی",
            source_title="منبع رسمی عمومی",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=False,
            is_active=True,
        )

    def _activate_subscription(self):
        order = PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            plan=self.plan,
            amount_irr=self.plan.price_irr,
            status=PaymentOrder.Status.APPROVED,
        )
        UserSubscription.objects.create(
            user=self.user,
            plan=self.plan,
            starts_at=timezone.now() - timedelta(minutes=1),
            ends_at=timezone.now() + timedelta(days=30),
            source_order=order,
        )

    def test_list_locks_exclusive_content_but_shows_free_content(self):
        response = self.client.get("/api/v1/academy/content/")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.data["has_active_subscription"])
        by_slug = {item["slug"]: item for item in response.data["results"]}
        self.assertTrue(by_slug["tax-trap-basics"]["is_locked"])
        self.assertIsNone(by_slug["tax-trap-basics"]["source_title"])
        self.assertFalse(by_slug["public-tax-basics"]["is_locked"])

    def test_exclusive_detail_is_denied_without_active_subscription(self):
        response = self.client.get("/api/v1/academy/content/tax-trap-basics/")
        self.assertEqual(response.status_code, 403)

    def test_free_detail_is_available_without_active_subscription(self):
        response = self.client.get("/api/v1/academy/content/public-tax-basics/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["body"], "متن عمومی آموزشی")

    def test_active_subscriber_can_read_exclusive_content_and_source(self):
        self._activate_subscription()
        response = self.client.get("/api/v1/academy/content/tax-trap-basics/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["source_title"], "منبع رسمی آزمایشی")
        self.assertEqual(response.data["body"], "متن اختصاصی آموزشی")

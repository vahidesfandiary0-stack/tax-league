from datetime import timedelta
from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.core.exceptions import ValidationError
from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIClient

from apps.payments.models import BazaarSubscriptionPurchase, PaymentOrder
from apps.payments.bazaar import verify_and_activate_bazaar_subscription
from apps.subscriptions.models import SubscriptionPlan, UserSubscription


class BazaarSubscriptionServiceTests(TestCase):
    def setUp(self):
        User = get_user_model()
        self.user = User.objects.create_user(
            phone_number="09120000101", display_name="خریدار بازار"
        )
        self.other_user = User.objects.create_user(
            phone_number="09120000102", display_name="حساب دیگر"
        )
        self.plan = SubscriptionPlan.objects.create(
            title="اشتراک ماهانه بازار",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )
        self.verified = {
            "purchased_at": timezone.now() - timedelta(minutes=1),
            "valid_until": timezone.now() + timedelta(days=30),
            "auto_renewing": True,
        }

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_verified_purchase_creates_approved_order_and_subscription(self, verify):
        verify.return_value = self.verified

        purchase, created = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-1"
        )

        self.assertTrue(created)
        self.assertEqual(purchase.product_id, "raqtiva_monthly")
        self.assertEqual(purchase.order.payment_provider, PaymentOrder.PaymentProvider.CAFEBAZAAR)
        self.assertEqual(purchase.order.status, PaymentOrder.Status.APPROVED)
        self.assertEqual(purchase.order.amount_irr, self.plan.price_irr)
        subscription = UserSubscription.objects.get(source_order=purchase.order)
        self.assertEqual(subscription.ends_at, self.verified["valid_until"])
        self.assertEqual(BazaarSubscriptionPurchase.objects.count(), 1)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_same_token_is_idempotent_for_same_user(self, verify):
        verify.return_value = self.verified
        first, created_first = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-2"
        )
        second, created_second = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-2"
        )

        self.assertTrue(created_first)
        self.assertFalse(created_second)
        self.assertEqual(first.pk, second.pk)
        self.assertEqual(PaymentOrder.objects.count(), 1)
        self.assertEqual(verify.call_count, 2)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_restore_refreshes_expiry_for_same_renewing_token(self, verify):
        first_expiry = timezone.now() + timedelta(days=30)
        renewed_expiry = timezone.now() + timedelta(days=60)
        verify.side_effect = [
            {
                "purchased_at": self.verified["purchased_at"],
                "valid_until": first_expiry,
                "auto_renewing": True,
            },
            {
                "purchased_at": self.verified["purchased_at"],
                "valid_until": renewed_expiry,
                "auto_renewing": True,
            },
        ]
        purchase, created = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-renew"
        )
        subscription = UserSubscription.objects.get(source_order=purchase.order)
        self.assertEqual(subscription.ends_at, first_expiry)

        refreshed, created_again = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-renew"
        )

        subscription.refresh_from_db()
        refreshed.refresh_from_db()
        self.assertTrue(created)
        self.assertFalse(created_again)
        self.assertEqual(refreshed.pk, purchase.pk)
        self.assertEqual(refreshed.valid_until, renewed_expiry)
        self.assertEqual(subscription.ends_at, renewed_expiry)
        self.assertEqual(PaymentOrder.objects.count(), 1)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_restore_recreates_missing_subscription_for_existing_purchase(self, verify):
        verify.return_value = self.verified
        purchase, created = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-repair"
        )
        self.assertTrue(created)
        original_subscription = UserSubscription.objects.get(source_order=purchase.order)
        original_subscription.delete()

        refreshed, created_again = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-repair"
        )

        self.assertFalse(created_again)
        self.assertEqual(refreshed.pk, purchase.pk)
        repaired = UserSubscription.objects.get(source_order=purchase.order)
        self.assertEqual(repaired.user, self.user)
        self.assertEqual(repaired.plan, self.plan)
        self.assertEqual(repaired.starts_at, purchase.purchased_at)
        self.assertEqual(repaired.ends_at, self.verified["valid_until"])
        self.assertEqual(repaired.status, UserSubscription.Status.ACTIVE)
        self.assertEqual(PaymentOrder.objects.count(), 1)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_restore_marks_existing_subscription_expired_when_bazaar_says_expired(self, verify):
        original_purchase_time = timezone.now() - timedelta(days=40)
        verify.side_effect = [
            {
                "purchased_at": original_purchase_time,
                "valid_until": timezone.now() + timedelta(days=30),
                "auto_renewing": True,
            },
            {
                "purchased_at": original_purchase_time,
                "valid_until": timezone.now() - timedelta(days=1),
                "auto_renewing": False,
            },
        ]
        purchase, _ = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-expired"
        )

        refreshed, created = verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-expired"
        )

        subscription = UserSubscription.objects.get(source_order=purchase.order)
        self.assertFalse(created)
        self.assertEqual(refreshed.pk, purchase.pk)
        self.assertEqual(subscription.status, UserSubscription.Status.EXPIRED)
        self.assertEqual(subscription.ends_at, refreshed.valid_until)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_token_cannot_be_claimed_by_another_account(self, verify):
        verify.return_value = self.verified
        verify_and_activate_bazaar_subscription(
            self.user, "raqtiva_monthly", "bazaar-token-3"
        )
        with self.assertRaises(ValidationError):
            verify_and_activate_bazaar_subscription(
                self.other_user, "raqtiva_monthly", "bazaar-token-3"
            )
        self.assertEqual(PaymentOrder.objects.count(), 1)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_unknown_sku_is_rejected_without_calling_bazaar(self, verify):
        with self.assertRaises(ValidationError):
            verify_and_activate_bazaar_subscription(
                self.user, "unlisted_product", "bazaar-token-4"
            )
        verify.assert_not_called()

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_missing_active_plan_does_not_grant_access(self, verify):
        verify.return_value = self.verified
        self.plan.is_active = False
        self.plan.save(update_fields=["is_active"])
        with self.assertRaises(ValidationError):
            verify_and_activate_bazaar_subscription(
                self.user, "raqtiva_monthly", "bazaar-token-5"
            )
        self.assertEqual(UserSubscription.objects.count(), 0)


class BazaarSubscriptionApiTests(TestCase):
    def setUp(self):
        self.client = APIClient()
        self.user = get_user_model().objects.create_user(
            phone_number="09120000111", display_name="کاربر بازار"
        )
        self.client.force_authenticate(user=self.user)
        self.plan = SubscriptionPlan.objects.create(
            title="اشتراک سه‌ماهه",
            period=SubscriptionPlan.Period.QUARTERLY,
            duration_days=90,
            price_irr=4_990_000,
        )
        self.verified = {
            "purchased_at": timezone.now() - timedelta(minutes=2),
            "valid_until": timezone.now() + timedelta(days=90),
            "auto_renewing": False,
        }

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_verify_endpoint_activates_subscription_without_client_price(self, verify):
        verify.return_value = self.verified
        response = self.client.post(
            "/api/v1/payments/bazaar/verify/",
            {"product_id": "raqtiva_quarterly", "purchase_token": "api-token-1"},
            format="json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.data["verified"])
        self.assertTrue(response.data["activated"])
        order = PaymentOrder.objects.get(user=self.user)
        self.assertEqual(order.amount_irr, self.plan.price_irr)
        self.assertNotIn("purchase_token", response.data)

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_verify_reports_existing_expired_purchase_as_inactive(self, verify):
        original_purchase_time = timezone.now() - timedelta(days=40)
        verify.side_effect = [
            {
                "purchased_at": original_purchase_time,
                "valid_until": timezone.now() + timedelta(days=30),
                "auto_renewing": True,
            },
            {
                "purchased_at": original_purchase_time,
                "valid_until": timezone.now() - timedelta(days=1),
                "auto_renewing": False,
            },
        ]
        payload = {
            "product_id": "raqtiva_quarterly",
            "purchase_token": "api-token-expired",
        }
        first = self.client.post(
            "/api/v1/payments/bazaar/verify/", payload, format="json"
        )
        second = self.client.post(
            "/api/v1/payments/bazaar/verify/", payload, format="json"
        )
        self.assertEqual(first.status_code, 200)
        self.assertTrue(first.data["activated"])
        self.assertEqual(second.status_code, 200)
        self.assertFalse(second.data["activated"])

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_restore_endpoint_rejects_malformed_inventory_items_without_failing_batch(self, verify):
        payload = {
            "purchases": [
                None,
                {"product_id": ["not-a-sku"], "purchase_token": "token"},
                {"product_id": "raqtiva_quarterly", "purchase_token": ""},
                {"product_id": "unknown_sku", "purchase_token": "token"},
            ]
        }
        response = self.client.post(
            "/api/v1/payments/bazaar/restore/", payload, format="json"
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["restored"], [])
        self.assertEqual(len(response.data["rejected"]), 4)
        verify.assert_not_called()

    @patch("apps.payments.bazaar._verify_subscription_with_bazaar")
    def test_restore_endpoint_processes_inventory_idempotently(self, verify):
        verify.return_value = self.verified
        payload = {
            "purchases": [
                {"product_id": "raqtiva_quarterly", "purchase_token": "restore-token-1"},
                {"product_id": "raqtiva_quarterly", "purchase_token": "restore-token-1"},
            ]
        }
        response = self.client.post(
            "/api/v1/payments/bazaar/restore/", payload, format="json"
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.data["restored"]), 2)
        self.assertEqual(len(response.data["rejected"]), 0)
        self.assertEqual(PaymentOrder.objects.filter(user=self.user).count(), 1)

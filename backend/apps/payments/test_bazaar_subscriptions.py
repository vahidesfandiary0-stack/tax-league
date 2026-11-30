import hashlib
from datetime import timedelta
from unittest.mock import patch

from django.utils import timezone
from rest_framework.test import APITestCase

from apps.accounts.models import User
from apps.payments.models import BazaarSubscriptionPurchase, PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription


class BazaarSubscriptionApiTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(phone_number="09120000771")
        self.client.force_authenticate(user=self.user)
        self.plan = SubscriptionPlan.objects.create(
            title="ماهانه",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )

    def _order(self):
        return PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
            plan=self.plan,
            amount_irr=self.plan.price_irr,
            plan_duration_days_snapshot=self.plan.duration_days,
        )

    def _verified_payload(self):
        now = timezone.now()
        return {
            "purchased_at": now - timedelta(minutes=2),
            "expires_at": now + timedelta(days=30),
            "auto_renewing": True,
            "bazaar_order_id": "bazaar-order-001",
            "linked_purchase_token": "",
        }

    @patch("apps.payments.bazaar_views.ensure_bazaar_ready")
    def test_create_order_uses_existing_plan_and_captures_duration(self, ready):
        response = self.client.post(
            "/api/v1/payments/bazaar/orders/",
            {"product_id": "raqtiva_monthly"},
            format="json",
        )
        self.assertEqual(response.status_code, 201)
        order = PaymentOrder.objects.get(pk=response.data["id"])
        self.assertEqual(order.plan_id, self.plan.id)
        self.assertEqual(order.amount_irr, 1_990_000)
        self.assertEqual(order.plan_duration_days_snapshot, 30)
        self.assertEqual(order.payment_provider, PaymentOrder.PaymentProvider.CAFEBAZAAR)
        ready.assert_called_once()

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_server_verified_purchase_activates_subscription_and_hashes_token(self, verify):
        verify.return_value = self._verified_payload()
        order = self._order()
        token = "secret-cafebazaar-purchase-token"

        response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{order.pk}/verify/",
            {"product_id": "raqtiva_monthly", "purchase_token": token},
            format="json",
        )

        self.assertEqual(response.status_code, 200, response.data)
        order.refresh_from_db()
        self.assertEqual(order.status, PaymentOrder.Status.APPROVED)
        self.assertEqual(order.payment_provider, PaymentOrder.PaymentProvider.CAFEBAZAAR)
        purchase = BazaarSubscriptionPurchase.objects.get(order=order)
        self.assertEqual(
            purchase.purchase_token_hash,
            hashlib.sha256(token.encode("utf-8")).hexdigest(),
        )
        self.assertNotEqual(purchase.purchase_token_hash, token)
        subscription = UserSubscription.objects.get(source_order=order)
        self.assertEqual(subscription.user_id, self.user.id)
        self.assertEqual(subscription.status, UserSubscription.Status.ACTIVE)
        self.assertEqual(subscription.ends_at, verify.return_value["expires_at"])

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_purchase_token_cannot_be_reused_for_another_order(self, verify):
        verify.return_value = self._verified_payload()
        first = self._order()
        second = self._order()
        payload = {
            "product_id": "raqtiva_monthly",
            "purchase_token": "one-time-token",
        }
        first_response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{first.pk}/verify/",
            payload,
            format="json",
        )
        self.assertEqual(first_response.status_code, 200)

        second_response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{second.pk}/verify/",
            payload,
            format="json",
        )
        self.assertEqual(second_response.status_code, 400)
        self.assertFalse(BazaarSubscriptionPurchase.objects.filter(order=second).exists())

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_restore_revalidates_only_purchase_bound_to_same_account(self, verify):
        verify.return_value = self._verified_payload()
        order = self._order()
        token = "restore-token"
        initial = self.client.post(
            f"/api/v1/payments/bazaar/orders/{order.pk}/verify/",
            {"product_id": "raqtiva_monthly", "purchase_token": token},
            format="json",
        )
        self.assertEqual(initial.status_code, 200)

        restored = self.client.post(
            "/api/v1/payments/bazaar/restore/",
            {"product_id": "raqtiva_monthly", "purchase_token": token},
            format="json",
        )
        self.assertEqual(restored.status_code, 200, restored.data)
        self.assertTrue(restored.data["restored"])
        self.assertEqual(UserSubscription.objects.filter(source_order=order).count(), 1)

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_linked_replacement_purchase_revokes_previous_entitlement(self, verify):
        now = timezone.now()
        old_token = "old-linked-token"
        old_order = PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            payment_provider=PaymentOrder.PaymentProvider.CAFEBAZAAR,
            plan=self.plan,
            amount_irr=self.plan.price_irr,
            plan_duration_days_snapshot=self.plan.duration_days,
            status=PaymentOrder.Status.APPROVED,
        )
        old_subscription = UserSubscription.objects.create(
            user=self.user,
            plan=self.plan,
            starts_at=now - timedelta(days=10),
            ends_at=now + timedelta(days=20),
            status=UserSubscription.Status.ACTIVE,
            source_order=old_order,
        )
        BazaarSubscriptionPurchase.objects.create(
            order=old_order,
            product_id="raqtiva_monthly",
            purchase_token_hash=hashlib.sha256(old_token.encode("utf-8")).hexdigest(),
            purchased_at=now - timedelta(days=10),
            valid_until=now + timedelta(days=20),
            auto_renewing=True,
            verified_at=now,
        )
        new_order = self._order()
        verified = self._verified_payload()
        verified["linked_purchase_token"] = old_token
        verify.return_value = verified

        response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{new_order.pk}/verify/",
            {"product_id": "raqtiva_monthly", "purchase_token": "new-linked-token"},
            format="json",
        )

        self.assertEqual(response.status_code, 200, response.data)
        old_subscription.refresh_from_db()
        self.assertEqual(old_subscription.status, UserSubscription.Status.REVOKED)
        self.assertLessEqual(old_subscription.ends_at, verified["purchased_at"])
        self.assertTrue(UserSubscription.objects.filter(
            source_order=new_order, status=UserSubscription.Status.ACTIVE
        ).exists())

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_product_id_must_match_order_plan(self, verify):
        order = self._order()
        response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{order.pk}/verify/",
            {"product_id": "raqtiva_annual", "purchase_token": "token"},
            format="json",
        )
        self.assertEqual(response.status_code, 400)
        verify.assert_not_called()

    @patch("apps.payments.bazaar_views.ensure_bazaar_ready")
    def test_unconfigured_bazaar_fails_closed_without_creating_order(self, ready):
        from apps.payments.bazaar import BazaarConfigurationError

        ready.side_effect = BazaarConfigurationError("credentials missing")
        response = self.client.post(
            "/api/v1/payments/bazaar/orders/",
            {"product_id": "raqtiva_monthly"},
            format="json",
        )
        self.assertEqual(response.status_code, 503)
        self.assertEqual(PaymentOrder.objects.count(), 0)

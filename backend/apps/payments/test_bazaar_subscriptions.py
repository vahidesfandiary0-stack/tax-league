import hashlib
import time
from datetime import timedelta
from unittest.mock import patch

from django.utils import timezone
from rest_framework.test import APITestCase

from apps.accounts.models import User
from apps.payments.models import BazaarSubscriptionPurchase, PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription

from django.core.cache import cache
from django.test import SimpleTestCase, override_settings

from .bazaar import BazaarVerificationError, verify_bazaar_subscription


@override_settings(
    BAZAAR_CLIENT_ID="client",
    BAZAAR_CLIENT_SECRET="secret",
    BAZAAR_REFRESH_TOKEN="refresh",
    BAZAAR_PACKAGE_NAME="ir.raqtiva.tax_league",
)
class CafeBazaarServerVerificationTests(SimpleTestCase):
    def setUp(self):
        cache.clear()

    @patch("apps.payments.bazaar._request_json")
    def test_valid_server_response_uses_authoritative_start_and_expiry(self, request_json):
        now = timezone.now()
        start_ms = int((now - timedelta(minutes=3)).timestamp() * 1000)
        expiry_ms = int((now + timedelta(days=30)).timestamp() * 1000)
        request_json.side_effect = [
            {"access_token": "server-access-token", "expires_in": 3600},
            {
                "paymentState": 1,
                "startTimeMillis": start_ms,
                "expiryTimeMillis": expiry_ms,
                "autoRenewing": True,
                "orderId": "bazaar-order-002",
                "linkedPurchaseToken": "previous-token",
                "developerPayload": "raqtiva:test-order",
            },
        ]

        result = verify_bazaar_subscription("raqtiva_monthly", "opaque-token")

        self.assertAlmostEqual(result["purchased_at"].timestamp(), start_ms / 1000, delta=1)
        self.assertAlmostEqual(result["expires_at"].timestamp(), expiry_ms / 1000, delta=1)
        self.assertTrue(result["auto_renewing"])
        self.assertEqual(result["bazaar_order_id"], "bazaar-order-002")
        self.assertEqual(result["linked_purchase_token"], "previous-token")
        self.assertEqual(result["developer_payload"], "raqtiva:test-order")
        self.assertEqual(request_json.call_count, 2)

    @patch("apps.payments.bazaar._request_json")
    def test_pending_or_refunded_payment_state_is_rejected(self, request_json):
        request_json.side_effect = [
            {"access_token": "server-access-token", "expires_in": 3600},
            {
                "paymentState": 0,
                "startTimeMillis": int(time.time() * 1000),
                "expiryTimeMillis": int((time.time() + 3600) * 1000),
            },
        ]
        with self.assertRaises(BazaarVerificationError):
            verify_bazaar_subscription("raqtiva_monthly", "opaque-token")

    @patch("apps.payments.bazaar._request_json")
    def test_expired_subscription_is_rejected(self, request_json):
        now_ms = int(time.time() * 1000)
        request_json.side_effect = [
            {"access_token": "server-access-token", "expires_in": 3600},
            {
                "paymentState": 1,
                "startTimeMillis": now_ms - 1000,
                "expiryTimeMillis": now_ms - 1,
            },
        ]
        with self.assertRaises(BazaarVerificationError):
            verify_bazaar_subscription("raqtiva_monthly", "opaque-token")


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
            "developer_payload": "",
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

        repeated = self.client.post(
            "/api/v1/payments/bazaar/orders/",
            {"product_id": "raqtiva_monthly"},
            format="json",
        )
        self.assertEqual(repeated.status_code, 201)
        self.assertEqual(repeated.data["id"], response.data["id"])
        self.assertEqual(PaymentOrder.objects.count(), 1)
        self.assertEqual(ready.call_count, 2)

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_server_verified_purchase_activates_subscription_and_hashes_token(self, verify):
        order = self._order()
        verify.return_value = self._verified_payload()
        verify.return_value["developer_payload"] = f"raqtiva:{order.pk}"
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
        first = self._order()
        second = self._order()
        verify.return_value = self._verified_payload()
        verify.return_value["developer_payload"] = f"raqtiva:{first.pk}"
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
        order = self._order()
        verify.return_value = self._verified_payload()
        verify.return_value["developer_payload"] = f"raqtiva:{order.pk}"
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
    def test_restore_recovers_interrupted_purchase_from_bound_order_payload(self, verify):
        order = self._order()
        verified = self._verified_payload()
        verified["developer_payload"] = f"raqtiva:{order.pk}"
        verify.return_value = verified

        response = self.client.post(
            "/api/v1/payments/bazaar/restore/",
            {"product_id": "raqtiva_monthly", "purchase_token": "lost-pending-token"},
            format="json",
        )

        self.assertEqual(response.status_code, 200, response.data)
        self.assertTrue(response.data["restored"])
        self.assertTrue(BazaarSubscriptionPurchase.objects.filter(order=order).exists())
        self.assertTrue(UserSubscription.objects.filter(source_order=order).exists())

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_restore_cannot_claim_purchase_order_from_another_account(self, verify):
        order = self._order()
        verified = self._verified_payload()
        verified["developer_payload"] = f"raqtiva:{order.pk}"
        verify.return_value = verified
        other_user = User.objects.create_user(phone_number="09120000772")
        self.client.force_authenticate(user=other_user)

        response = self.client.post(
            "/api/v1/payments/bazaar/restore/",
            {"product_id": "raqtiva_monthly", "purchase_token": "other-account-token"},
            format="json",
        )

        self.assertEqual(response.status_code, 404)
        self.assertFalse(BazaarSubscriptionPurchase.objects.filter(order=order).exists())
        self.assertFalse(UserSubscription.objects.filter(source_order=order).exists())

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
        verified["developer_payload"] = f"raqtiva:{new_order.pk}"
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

        old_verified = self._verified_payload()
        old_verified["developer_payload"] = f"raqtiva:{old_order.pk}"
        verify.return_value = old_verified
        old_restore = self.client.post(
            "/api/v1/payments/bazaar/restore/",
            {"product_id": "raqtiva_monthly", "purchase_token": old_token},
            format="json",
        )
        self.assertEqual(old_restore.status_code, 400)
        old_subscription.refresh_from_db()
        self.assertEqual(old_subscription.status, UserSubscription.Status.REVOKED)

    @patch("apps.payments.bazaar_views.verify_bazaar_subscription")
    def test_purchase_payload_must_match_order(self, verify):
        order = self._order()
        verify.return_value = self._verified_payload()
        verify.return_value["developer_payload"] = "raqtiva:another-order"

        response = self.client.post(
            f"/api/v1/payments/bazaar/orders/{order.pk}/verify/",
            {"product_id": "raqtiva_monthly", "purchase_token": "copied-token"},
            format="json",
        )

        self.assertEqual(response.status_code, 400)
        self.assertFalse(BazaarSubscriptionPurchase.objects.filter(order=order).exists())
        self.assertFalse(UserSubscription.objects.filter(source_order=order).exists())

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

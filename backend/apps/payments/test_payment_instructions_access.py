from unittest.mock import patch

from django.contrib.auth import get_user_model
from django.test import TestCase
from rest_framework.test import APIClient

from apps.payments.models import PaymentOrder
from apps.subscriptions.models import SubscriptionPlan


class PaymentInstructionsAccessTests(TestCase):
    def setUp(self):
        self.user = get_user_model().objects.create_user(
            phone_number="09128887771", display_name="خریدار اشتراک"
        )
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        self.plan = SubscriptionPlan.objects.create(
            title="طرح ماهانه",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )

    @patch(
        "apps.payments.views.get_payment_instructions",
        return_value={"card_number": "6037990000000000", "account_holder": "صاحب حساب"},
    )
    def test_card_details_are_hidden_until_subscription_order_exists(self, get_instructions):
        before_order = self.client.get("/api/v1/payments/instructions/")
        assert before_order.status_code == 200
        assert before_order.data["configured"] is False
        assert "card_number" not in before_order.data
        get_instructions.assert_not_called()

        PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            plan=self.plan,
            amount_irr=self.plan.price_irr,
            plan_duration_days_snapshot=self.plan.duration_days,
            status=PaymentOrder.Status.AWAITING_PAYMENT,
        )
        after_order = self.client.get("/api/v1/payments/instructions/")
        assert after_order.status_code == 200
        assert after_order.data["configured"] is True
        assert after_order.data["card_number"] == "6037990000000000"
        get_instructions.assert_called_once()

    @patch(
        "apps.payments.views.get_payment_instructions",
        return_value={"card_number": "6037990000000000", "account_holder": "صاحب حساب"},
    )
    def test_rejected_order_keeps_card_details_available_for_resubmission(self, get_instructions):
        PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            plan=self.plan,
            amount_irr=self.plan.price_irr,
            plan_duration_days_snapshot=self.plan.duration_days,
            status=PaymentOrder.Status.REJECTED,
        )
        response = self.client.get("/api/v1/payments/instructions/")
        assert response.status_code == 200
        assert response.data["configured"] is True
        assert response.data["card_number"] == "6037990000000000"
        get_instructions.assert_called_once()

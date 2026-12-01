from django.test import TestCase

from .models import AcademyContent, AcademyQuizQuestion


class AcademyCapitalGainActivityScopeTests(TestCase):
    def test_short_holding_period_question_states_asset_is_business_related(self):
        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=5)

        self.assertIn("مرتبط با فعالیت اقتصادی شرکت است", question.prompt)
        self.assertIn("صورتحساب الکترونیکی خرید", question.prompt)
        self.assertIn("صورتحساب الکترونیکی انتقال", question.prompt)
        self.assertIn("تبصره‌های ۱۰، ۱۱ و ۱۳", question.prompt)
        self.assertIn("تبصره ۱۳", question.rationales["B"])
        self.assertIn("دارایی نامرتبط", question.rationales["B"])
        self.assertIn("تبصره ۱۳", question.explanation)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

    def test_loss_making_question_uses_invoice_dates_for_holding_period(self):
        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=6)

        self.assertIn("صورتحساب الکترونیکی خرید", question.prompt)
        self.assertIn("صورتحساب الکترونیکی انتقال", question.prompt)
        self.assertIn("تاریخ صدور صورتحساب الکترونیکی خرید", question.explanation)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

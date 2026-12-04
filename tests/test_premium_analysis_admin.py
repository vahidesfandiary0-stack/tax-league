from django.contrib.admin.sites import AdminSite
from django.test import RequestFactory, TestCase, override_settings
from django.forms.models import model_to_dict
from django.contrib.auth import get_user_model

from apps.questions.admin import (
    PREMIUM_CONTENT_FIELDS,
    QuestionAdmin,
    QuestionAdminForm,
    is_premium_content_owner,
)
from apps.questions.models import Question


class PremiumAnalysisAdminPermissionTests(TestCase):
    def setUp(self):
        User = get_user_model()
        self.owner = User.objects.create_superuser(
            phone_number="09120000101",
            password="test-password",
        )
        self.other_superuser = User.objects.create_superuser(
            phone_number="09120000102",
            password="test-password",
        )
        self.question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال آزمایشی برای کنترل دسترسی تحلیل اختصاصی؟",
            author=self.owner,
            premium_analysis={
                "trap_analysis": "تحلیل تله",
                "solving_technique": "روش حل",
                "option_analysis": "تحلیل گزینه‌ها",
                "golden_points": "نکات طلایی",
                "fast_solution": "راه‌حل سریع",
                "similar_exercise": "تمرین مشابه",
                "learning_summary": "جمع‌بندی",
                "is_ready": False,
            },
        )
        self.factory = RequestFactory()
        self.model_admin = QuestionAdmin(Question, AdminSite())

    @override_settings(QUESTION_PREMIUM_OWNER_IDS=())
    def test_empty_allowlist_denies_even_superusers(self):
        self.assertFalse(is_premium_content_owner(self.owner))
        request = self.factory.get("/admin/")
        request.user = self.owner
        form_class = self.model_admin.get_form(request, self.question)
        form = form_class(instance=self.question)
        for field in PREMIUM_CONTENT_FIELDS + ("option_analyses_json", "premium_is_ready"):
            self.assertTrue(form.fields[field].disabled)

    @override_settings(QUESTION_PREMIUM_OWNER_IDS=(999999,))
    def test_superuser_outside_allowlist_cannot_edit_or_approve(self):
        self.assertFalse(is_premium_content_owner(self.owner))
        request = self.factory.get("/admin/")
        request.user = self.owner
        form_class = self.model_admin.get_form(request, self.question)
        form = form_class(instance=self.question)
        for field in PREMIUM_CONTENT_FIELDS + ("option_analyses_json", "premium_is_ready"):
            self.assertTrue(form.fields[field].disabled)

    @override_settings(QUESTION_PREMIUM_OWNER_IDS=(1,))
    def test_allowlisted_superuser_can_edit_premium_fields(self):
        with override_settings(QUESTION_PREMIUM_OWNER_IDS=(self.owner.pk,)):
            self.assertTrue(is_premium_content_owner(self.owner))
            request = self.factory.get("/admin/")
            request.user = self.owner
            form_class = self.model_admin.get_form(request, self.question)
            form = form_class(instance=self.question)
            for field in PREMIUM_CONTENT_FIELDS + ("option_analyses_json", "premium_is_ready"):
                self.assertFalse(form.fields[field].disabled)


class PremiumOptionAnalysisFormTests(PremiumAnalysisAdminPermissionTests):
    @override_settings(QUESTION_PREMIUM_OWNER_IDS=(1,))
    def test_owner_can_save_structured_per_option_explanations(self):
        with override_settings(QUESTION_PREMIUM_OWNER_IDS=(self.owner.pk,)):
            data = model_to_dict(self.question)
            data.update({
                "variant_config": "{}",
                "option_analyses_json": '[{"option_text":"گزینه الف","analysis":"این گزینه به دلیل برداشت نادرست از نص قانون غلط است."}]',
                "premium_is_ready": "",
            })
            form = QuestionAdminForm(data=data, instance=self.question)
            self.assertTrue(form.is_valid(), form.errors)
            saved = form.save()
            self.assertEqual(
                saved.premium_analysis["option_analyses"],
                [{
                    "option_text": "گزینه الف",
                    "analysis": "این گزینه به دلیل برداشت نادرست از نص قانون غلط است.",
                }],
            )

    def test_duplicate_option_text_is_rejected(self):
        data = model_to_dict(self.question)
        data.update({
            "option_analyses_json": (
                '[{"option_text":"گزینه الف","analysis":"تحلیل اول"},'
                '{"option_text":"گزینه الف","analysis":"تحلیل دوم"}]'
            ),
            "premium_is_ready": "",
        })
        form = QuestionAdminForm(data=data, instance=self.question)
        self.assertFalse(form.is_valid())
        self.assertIn("option_analyses_json", form.errors)

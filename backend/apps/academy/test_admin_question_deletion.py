from django.contrib.admin.sites import AdminSite
from django.test import RequestFactory, TestCase
from django.utils import timezone

from apps.accounts.models import User
from .admin import AcademyQuizQuestionAdmin
from .models import AcademyContent, AcademyQuizQuestion


class AcademyQuestionDeletionReviewTests(TestCase):
    def setUp(self):
        self.author = User.objects.create_user(phone_number="09120000881")
        self.reviewer = User.objects.create_user(phone_number="09120000882")
        self.reviewer.is_superuser = True
        self.reviewer.is_staff = True
        self.reviewer.save(update_fields=["is_superuser", "is_staff"])
        self.request = RequestFactory().post("/admin/")
        self.request.user = self.reviewer
        self.admin = AcademyQuizQuestionAdmin(AcademyQuizQuestion, AdminSite())

    def make_question(self, suffix):
        content = AcademyContent.objects.create(
            slug=f"delete-review-{suffix}",
            title="درس تأییدشده",
            summary="خلاصه",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن آموزشی",
            source_title="قانون مالیات",
            source_url="https://qavanin.ir/",
            author=self.author,
            reviewer=self.reviewer,
            reviewed_at=timezone.now(),
            review_status=AcademyContent.ReviewStatus.APPROVED,
            is_active=True,
        )
        question = AcademyQuizQuestion.objects.create(
            content=content,
            prompt="کدام گزینه صحیح است؟",
            options=[
                {"key": "A", "text": "گزینه الف"},
                {"key": "B", "text": "گزینه ب"},
                {"key": "C", "text": "گزینه ج"},
                {"key": "D", "text": "گزینه د"},
            ],
            correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            trap_type="legal_interpretation",
            is_active=True,
        )
        return content, question

    def assert_reopened(self, content):
        content.refresh_from_db()
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(content.is_active)
        self.assertIsNone(content.reviewer_id)
        self.assertIsNone(content.reviewed_at)

    def test_single_question_deletion_reopens_approved_lesson(self):
        content, question = self.make_question("single")
        self.admin.delete_model(self.request, question)
        self.assertFalse(AcademyQuizQuestion.objects.filter(pk=question.pk).exists())
        self.assert_reopened(content)

    def test_bulk_question_deletion_reopens_every_affected_lesson(self):
        first_content, first_question = self.make_question("bulk-one")
        second_content, second_question = self.make_question("bulk-two")
        queryset = AcademyQuizQuestion.objects.filter(
            pk__in=[first_question.pk, second_question.pk]
        )
        self.admin.delete_queryset(self.request, queryset)
        self.assertFalse(queryset.exists())
        self.assert_reopened(first_content)
        self.assert_reopened(second_content)

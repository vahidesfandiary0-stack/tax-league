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
            review_status=AcademyContent.ReviewStatus.APPROVED,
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
            review_status=AcademyContent.ReviewStatus.APPROVED,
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

    def test_all_approved_content_is_unlocked_without_subscription(self):
        response = self.client.get("/api/v1/academy/content/")
        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.data["has_active_subscription"])
        by_slug = {item["slug"]: item for item in response.data["results"]}
        self.assertFalse(by_slug["tax-trap-basics"]["is_locked"])
        self.assertEqual(by_slug["tax-trap-basics"]["source_title"], "منبع رسمی آزمایشی")
        self.assertFalse(by_slug["public-tax-basics"]["is_locked"])

    def test_exclusive_detail_is_available_without_subscription(self):
        response = self.client.get("/api/v1/academy/content/tax-trap-basics/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["body"], "متن اختصاصی آموزشی")

    def test_free_detail_is_available_without_active_subscription(self):
        response = self.client.get("/api/v1/academy/content/public-tax-basics/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["body"], "متن عمومی آموزشی")

    def test_active_subscriber_can_read_exclusive_content_and_source(self):
        from .models import AcademySource

        self._activate_subscription()
        AcademySource.objects.create(
            content=self.exclusive,
            source_type=AcademySource.SourceType.CIRCULAR,
            title="بخشنامه آزمایشی",
            url="https://regulation.tax.gov.ir/",
            notes="یادداشت داخلی بازبین؛ برای انتشار نیست",
        )
        response = self.client.get("/api/v1/academy/content/tax-trap-basics/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["source_title"], "منبع رسمی آزمایشی")
        self.assertEqual(response.data["body"], "متن اختصاصی آموزشی")
        self.assertEqual(len(response.data["sources"]), 1)
        self.assertNotIn("notes", response.data["sources"][0])


class AcademyLegacyCourseApiTests(TestCase):
    def setUp(self):
        from .models import Course, Lesson, Section

        self.Course = Course
        self.Lesson = Lesson
        self.Section = Section
        self.user = User.objects.create_user(phone_number="09120000992")
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        self.course = Course.objects.create(
            title="دوره آزمایشی",
            slug="legacy-course",
            description="تست حفظ ساختار قبلی",
            is_published=True,
        )
        self.free_section = Section.objects.create(
            course=self.course,
            title="بخش رایگان",
            access_level=Section.AccessLevel.FREE,
            position=1,
            is_published=True,
        )
        self.premium_section = Section.objects.create(
            course=self.course,
            title="بخش اشتراکی",
            access_level=Section.AccessLevel.PREMIUM,
            position=3,
            is_published=True,
        )
        self.lesson = Lesson.objects.create(
            section=self.free_section,
            title="درس رایگان",
            content="متن درس",
            position=1,
            is_published=True,
        )

    def test_legacy_course_routes_remain_available(self):
        listing = self.client.get("/api/v1/academy/courses/")
        self.assertEqual(listing.status_code, 200)
        self.assertEqual(len(listing.data), 1)
        self.assertEqual(listing.data[0]["slug"], "legacy-course")

        detail = self.client.get("/api/v1/academy/courses/legacy-course/")
        self.assertEqual(detail.status_code, 200)
        sections = {item["id"]: item for item in detail.data["sections"]}
        self.assertFalse(sections[str(self.free_section.id)]["locked"])
        self.assertFalse(sections[str(self.premium_section.id)]["locked"])

    def test_legacy_lesson_routes_are_open_without_subscription(self):
        free_lessons = self.client.get(
            f"/api/v1/academy/sections/{self.free_section.id}/lessons/"
        )
        self.assertEqual(free_lessons.status_code, 200)
        self.assertEqual(free_lessons.data["lessons"][0]["id"], str(self.lesson.id))

        premium_lessons = self.client.get(
            f"/api/v1/academy/sections/{self.premium_section.id}/lessons/"
        )
        self.assertEqual(premium_lessons.status_code, 200)

    def test_legacy_lesson_detail_route_remains_available(self):
        response = self.client.get(
            f"/api/v1/academy/lessons/{self.lesson.id}/"
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["title"], "درس رایگان")



class AcademyEditorialWorkflowTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user(phone_number="09120000993")
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)

    def test_unapproved_content_is_listed_as_locked_preview_but_not_retrievable(self):
        content = AcademyContent.objects.create(
            slug="unreviewed-tax-trap",
            title="محتوای در حال آماده‌سازی",
            summary="پیش‌نمایش سرفصل بدون انتشار متن",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن پیش‌نویس محرمانه",
            source_title="منبع رسمی",
            source_url="https://regulation.tax.gov.ir/",
            is_active=False,
            review_status=AcademyContent.ReviewStatus.DRAFT,
        )
        listing = self.client.get("/api/v1/academy/content/")
        self.assertEqual(listing.status_code, 200)
        item = next(
            row for row in listing.data["results"] if row["slug"] == content.slug
        )
        self.assertTrue(item["is_locked"])
        self.assertEqual(item["publication_status"], "preparing")
        self.assertIsNone(item["source_title"])
        self.assertNotIn("body", item)
        detail = self.client.get(f"/api/v1/academy/content/{content.slug}/")
        self.assertEqual(detail.status_code, 404)

    def test_in_review_content_is_listed_but_remains_locked(self):
        content = AcademyContent.objects.create(
            slug="tax-trap-in-review",
            title="محتوای در انتظار بازبینی",
            summary="فقط عنوان و خلاصه قابل مشاهده است",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن کامل نباید منتشر شود",
            source_title="منبع رسمی",
            source_url="https://regulation.tax.gov.ir/",
            review_status=AcademyContent.ReviewStatus.IN_REVIEW,
        )
        response = self.client.get("/api/v1/academy/content/")
        self.assertEqual(response.status_code, 200)
        item = next(
            row for row in response.data["results"] if row["slug"] == content.slug
        )
        self.assertTrue(item["is_locked"])
        self.assertEqual(item["publication_status"], "in_review")
        self.assertIsNone(item["source_title"])
        detail = self.client.get(f"/api/v1/academy/content/{content.slug}/")
        self.assertEqual(detail.status_code, 404)


class AcademyQuizApiTests(TestCase):
    def setUp(self):
        from .models import AcademyQuizQuestion

        self.user = User.objects.create_user(phone_number="09120000994")
        self.other_user = User.objects.create_user(phone_number="09120000995")
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        self.content = AcademyContent.objects.create(
            slug="quiz-trap-test",
            title="آزمون تله مالیاتی",
            summary="آزمون آزمایشی",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن آموزشی",
            source_title="قانون نمونه",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=False,
            is_active=True,
            review_status=AcademyContent.ReviewStatus.APPROVED,
        )
        self.question = AcademyQuizQuestion.objects.create(
            content=self.content,
            prompt="کدام گزینه صحیح است؟",
            options=[
                {"key": "A", "text": "گزینه الف"},
                {"key": "B", "text": "گزینه ب"},
                {"key": "C", "text": "گزینه ج"},
                {"key": "D", "text": "گزینه د"},
            ],
            correct_option_key="B",
            rationales={
                "A": "این گزینه به دلیل اول نادرست است.",
                "B": "این گزینه با حکم قانونی منطبق است.",
                "C": "این گزینه دام محاسباتی دارد.",
                "D": "این گزینه دام زمانی دارد.",
            },
            explanation="توضیح مستقل پاسخ صحیح.",
            trap_type="legal_interpretation",
            is_active=True,
        )

    def test_quiz_endpoint_does_not_disclose_answer_or_rationales(self):
        response = self.client.get(
            f"/api/v1/academy/content/{self.content.slug}/quiz/"
        )
        self.assertEqual(response.status_code, 200)
        question = response.data["questions"][0]
        self.assertEqual(len(question["options"]), 4)
        self.assertNotIn("correct_option_key", question)
        self.assertNotIn("rationales", question)

    def test_submission_returns_result_and_option_by_option_review(self):
        submitted = self.client.post(
            f"/api/v1/academy/content/{self.content.slug}/quiz/",
            {
                "answers": [{
                    "question_id": str(self.question.id),
                    "selected_option_key": "A",
                }]
            },
            format="json",
        )
        self.assertEqual(submitted.status_code, 201)
        self.assertEqual(submitted.data["correct_answers"], 0)
        self.assertEqual(submitted.data["league_score_added"], 0)
        self.assertNotIn("correct_option_key", submitted.data)
        self.assertNotIn("rationales", submitted.data)

        # Detailed answer review is available to every user.
        review = self.client.get(submitted.data["review_url"])
        self.assertEqual(review.status_code, 200)
        answer = review.data["answers"][0]
        self.assertEqual(answer["correct_option_key"], "B")
        self.assertEqual(answer["selected_option_key"], "A")
        self.assertEqual(answer["trap_type"], "legal_interpretation")
        self.assertEqual(len(answer["rationales"]), 4)
        self.assertIn("دام محاسباتی", answer["rationales"]["C"])

        plan = SubscriptionPlan.objects.create(
            title="اشتراک تحلیل آزمون",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )
        order = PaymentOrder.objects.create(
            user=self.user,
            product_type=PaymentOrder.ProductType.SUBSCRIPTION,
            plan=plan,
            amount_irr=plan.price_irr,
            status=PaymentOrder.Status.APPROVED,
        )
        UserSubscription.objects.create(
            user=self.user,
            plan=plan,
            starts_at=timezone.now() - timedelta(minutes=1),
            ends_at=timezone.now() + timedelta(days=30),
            source_order=order,
        )
        review = self.client.get(submitted.data["review_url"])
        self.assertEqual(review.status_code, 200)
        answer = review.data["answers"][0]
        self.assertEqual(answer["correct_option_key"], "B")
        self.assertEqual(answer["selected_option_key"], "A")
        self.assertEqual(answer["trap_type"], "legal_interpretation")
        self.assertEqual(len(answer["rationales"]), 4)
        self.assertIn("دام محاسباتی", answer["rationales"]["C"])

    def test_user_cannot_read_another_users_attempt(self):
        submitted = self.client.post(
            f"/api/v1/academy/content/{self.content.slug}/quiz/",
            {"answers": []},
            format="json",
        )
        self.assertEqual(submitted.status_code, 201)
        attempt_id = submitted.data["attempt_id"]
        self.client.force_authenticate(user=self.other_user)
        response = self.client.get(
            f"/api/v1/academy/quiz/attempts/{attempt_id}/"
        )
        self.assertEqual(response.status_code, 404)

    def test_invalid_or_foreign_question_is_rejected(self):
        response = self.client.post(
            f"/api/v1/academy/content/{self.content.slug}/quiz/",
            {"answers": [{
                "question_id": "00000000-0000-0000-0000-000000000001",
                "selected_option_key": "A",
            }]},
            format="json",
        )
        self.assertEqual(response.status_code, 400)


    def test_premium_quiz_is_available_without_active_subscription(self):
        premium = AcademyContent.objects.create(
            slug="premium-quiz-trap-test",
            title="آزمون اختصاصی",
            summary="محتوای اختصاصی",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن",
            source_title="قانون نمونه",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=True,
            is_active=True,
            review_status=AcademyContent.ReviewStatus.APPROVED,
        )
        response = self.client.get(
            f"/api/v1/academy/content/{premium.slug}/quiz/"
        )
        self.assertEqual(response.status_code, 200)

    def test_malformed_question_id_is_rejected_without_server_error(self):
        response = self.client.post(
            f"/api/v1/academy/content/{self.content.slug}/quiz/",
            {"answers": [{
                "question_id": "not-a-uuid",
                "selected_option_key": "A",
            }]},
            format="json",
        )
        self.assertEqual(response.status_code, 400)



    def test_active_question_requires_trap_taxonomy(self):
        from django.core.exceptions import ValidationError

        self.question.trap_type = ""
        with self.assertRaises(ValidationError):
            self.question.full_clean()

    def test_quiz_options_reject_hidden_answer_metadata(self):
        from django.core.exceptions import ValidationError

        self.question.options[0]["correct_option_key"] = "B"
        with self.assertRaises(ValidationError):
            self.question.full_clean()


class AcademyQuizHistoryTests(TestCase):
    def setUp(self):
        from .models import AcademyQuizQuestion

        self.user = User.objects.create_user(phone_number="09120000996")
        self.other_user = User.objects.create_user(phone_number="09120000997")
        self.client = APIClient()
        self.client.force_authenticate(user=self.user)
        self.plan = SubscriptionPlan.objects.create(
            title="اشتراک تحلیل آکادمی",
            period=SubscriptionPlan.Period.MONTHLY,
            duration_days=30,
            price_irr=1_990_000,
        )
        self.content = AcademyContent.objects.create(
            slug="history-trap-test",
            title="آزمون تاریخچه",
            summary="آزمون آزمایشی",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن",
            source_title="قانون نمونه",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=False,
            is_active=True,
            review_status=AcademyContent.ReviewStatus.APPROVED,
        )
        self.question = AcademyQuizQuestion.objects.create(
            content=self.content,
            prompt="کدام گزینه درست است؟",
            options=[
                {"key": "A", "text": "الف"}, {"key": "B", "text": "ب"},
                {"key": "C", "text": "ج"}, {"key": "D", "text": "د"},
            ],
            correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            explanation="توضیح",
            trap_type="legal_interpretation",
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

    def _submit(self, selected):
        return self.client.post(
            f"/api/v1/academy/content/{self.content.slug}/quiz/",
            {"answers": [{
                "question_id": str(self.question.id),
                "selected_option_key": selected,
            }]},
            format="json",
        )

    def test_history_and_learning_gaps_only_include_current_user(self):
        self._activate_subscription()
        self.assertEqual(self._submit("A").status_code, 201)
        self.assertEqual(self._submit("C").status_code, 201)
        response = self.client.get("/api/v1/academy/quiz/attempts/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.data["history"]), 2)
        self.assertEqual(len(response.data["learning_gaps"]), 1)
        gap = response.data["learning_gaps"][0]
        self.assertEqual(gap["wrong_answers"], 2)
        self.assertEqual(gap["error_rate"], 100.0)
        self.assertEqual(gap["trap_type"], "legal_interpretation")
        self.assertEqual(gap["common_wrong_options"][0]["count"], 1)
        self.assertEqual(response.data["league_score_added"], 0)


    def test_detailed_learning_gaps_are_available_without_active_subscription(self):
        self.assertEqual(self._submit("A").status_code, 201)
        response = self.client.get("/api/v1/academy/quiz/attempts/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.data["history"]), 1)
        self.assertEqual(len(response.data["learning_gaps"]), 1)
        self.assertFalse(response.data["learning_gaps_locked"])

    def test_history_is_private_and_limit_is_bounded(self):
        self._submit("B")
        self.client.force_authenticate(user=self.other_user)
        response = self.client.get("/api/v1/academy/quiz/attempts/?limit=999")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["history"], [])
        self.assertEqual(response.data["learning_gaps"], [])
        self.assertFalse(response.data["learning_gaps_locked"])

    def test_skipped_question_is_not_counted_as_wrong_answer(self):
        self._activate_subscription()
        self.assertEqual(self._submit("").status_code, 201)
        response = self.client.get("/api/v1/academy/quiz/attempts/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["learning_gaps"], [])

    def test_premium_attempt_review_is_available_without_subscription(self):
        from .models import AcademyQuizAttempt

        premium = AcademyContent.objects.create(
            slug="premium-review-lock-test",
            title="تحلیل اختصاصی",
            summary="محتوای اشتراکی",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن",
            source_title="قانون",
            source_url="https://regulation.tax.gov.ir/",
            is_exclusive=True,
            is_active=True,
            review_status=AcademyContent.ReviewStatus.APPROVED,
        )
        attempt = AcademyQuizAttempt.objects.create(
            user=self.user, content=premium, total_questions=1, correct_answers=0
        )
        response = self.client.get(
            f"/api/v1/academy/quiz/attempts/{attempt.id}/"
        )
        self.assertEqual(response.status_code, 200)


class AcademyEditorialApprovalTests(TestCase):
    def setUp(self):
        from django.contrib.admin.sites import AdminSite
        from django.test import RequestFactory
        from .admin import AcademyContentAdmin

        self.author = User.objects.create_user(phone_number="09120000998")
        self.reviewer = User.objects.create_user(phone_number="09120000999")
        self.reviewer.is_superuser = True
        self.reviewer.is_staff = True
        self.reviewer.save(update_fields=["is_superuser", "is_staff"])
        self.factory = RequestFactory()
        self.model_admin = AcademyContentAdmin(AcademyContent, AdminSite())
        self.content = AcademyContent.objects.create(
            slug="editorial-approval-test",
            title="محتوای در انتظار بازبینی",
            summary="خلاصه",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن",
            source_title="قانون",
            source_url="https://regulation.tax.gov.ir/",
            author=self.author,
            is_active=False,
            review_status=AcademyContent.ReviewStatus.DRAFT,
        )

    def test_approval_requires_separate_review_step_by_another_user(self):
        request = self.factory.post("/admin/")
        request.user = self.reviewer
        self.content.review_status = AcademyContent.ReviewStatus.APPROVED
        self.content.is_active = True
        self.model_admin.save_model(request, self.content, None, True)
        self.content.refresh_from_db()
        self.assertEqual(self.content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(self.content.is_active)
        self.assertIsNone(self.content.reviewer_id)

        self.content.review_status = AcademyContent.ReviewStatus.APPROVED
        self.content.is_active = True
        self.model_admin.save_model(request, self.content, None, True)
        self.content.refresh_from_db()
        self.assertEqual(self.content.review_status, AcademyContent.ReviewStatus.APPROVED)
        self.assertTrue(self.content.is_active)
        self.assertEqual(self.content.reviewer_id, self.reviewer.id)

    def test_author_cannot_approve_own_content(self):
        request = self.factory.post("/admin/")
        request.user = self.author
        self.content.review_status = AcademyContent.ReviewStatus.IN_REVIEW
        self.content.save(update_fields=["review_status"])
        self.content.review_status = AcademyContent.ReviewStatus.APPROVED
        self.content.is_active = True
        self.model_admin.save_model(request, self.content, None, True)
        self.content.refresh_from_db()
        self.assertEqual(self.content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(self.content.is_active)

    def test_legal_source_change_during_approval_returns_content_to_review(self):
        from unittest.mock import Mock
        from .models import AcademySource

        request = self.factory.post("/admin/")
        request.user = self.reviewer
        self.content.review_status = AcademyContent.ReviewStatus.IN_REVIEW
        self.content.save(update_fields=["review_status"])
        self.content.review_status = AcademyContent.ReviewStatus.APPROVED
        self.content.is_active = True
        self.model_admin.save_model(request, self.content, None, True)

        # Simulate an inline legal source being added in the same admin save.
        AcademySource.objects.create(
            content=self.content,
            source_type=AcademySource.SourceType.LAW,
            title="منبع افزوده‌شده",
            url="https://qavanin.ir/",
            is_primary=True,
        )
        form = Mock()
        form.instance = self.content
        form.save_m2m = Mock()
        self.model_admin.save_related(request, form, [], True)

        self.content.refresh_from_db()
        self.assertEqual(self.content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(self.content.is_active)
        self.assertIsNone(self.content.reviewer_id)
        self.assertIsNone(self.content.reviewed_at)

    def test_editing_active_question_deactivates_it_and_reopens_content_review(self):
        from django.contrib.admin.sites import AdminSite
        from .admin import AcademyQuizQuestionAdmin
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.create(
            slug="question-review-parent",
            title="درس تأییدشده",
            summary="خلاصه",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن",
            source_title="قانون",
            source_url="https://qavanin.ir/",
            author=self.author,
            reviewer=self.reviewer,
            reviewed_at=timezone.now(),
            review_status=AcademyContent.ReviewStatus.APPROVED,
            is_active=True,
        )
        question = AcademyQuizQuestion.objects.create(
            content=content,
            prompt="پرسش اولیه",
            options=[
                {"key": "A", "text": "الف"}, {"key": "B", "text": "ب"},
                {"key": "C", "text": "ج"}, {"key": "D", "text": "د"},
            ],
            correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            trap_type="legal_interpretation",
            is_active=True,
        )
        admin = AcademyQuizQuestionAdmin(AcademyQuizQuestion, AdminSite())
        request = self.factory.post("/admin/")
        request.user = self.reviewer
        question.prompt = "پرسش اصلاح‌شده"
        admin.save_model(request, question, None, True)

        question.refresh_from_db()
        content.refresh_from_db()
        self.assertFalse(question.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(content.is_active)
        self.assertIsNone(content.reviewer_id)


    def test_moving_question_reopens_both_approved_lessons(self):
        from django.contrib.admin.sites import AdminSite
        from .admin import AcademyQuizQuestionAdmin
        from .models import AcademyQuizQuestion

        def approved_content(slug):
            return AcademyContent.objects.create(
                slug=slug, title="درس تأییدشده", summary="خلاصه",
                category=AcademyContent.Category.TRAPOLOGY, body="متن",
                source_title="قانون", source_url="https://qavanin.ir/",
                author=self.author, reviewer=self.reviewer, reviewed_at=timezone.now(),
                review_status=AcademyContent.ReviewStatus.APPROVED, is_active=True,
            )

        original = approved_content("question-move-original")
        destination = approved_content("question-move-destination")
        question = AcademyQuizQuestion.objects.create(
            content=original, prompt="سؤال قابل انتقال", options=[
                {"key": "A", "text": "الف"}, {"key": "B", "text": "ب"},
                {"key": "C", "text": "ج"}, {"key": "D", "text": "د"},
            ], correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            trap_type="legal_interpretation", is_active=True,
        )
        admin = AcademyQuizQuestionAdmin(AcademyQuizQuestion, AdminSite())
        request = self.factory.post("/admin/")
        request.user = self.reviewer
        question.content = destination
        admin.save_model(request, question, None, True)

        question.refresh_from_db()
        original.refresh_from_db()
        destination.refresh_from_db()
        self.assertFalse(question.is_active)
        for content in (original, destination):
            self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
            self.assertFalse(content.is_active)
            self.assertIsNone(content.reviewer_id)

    def test_editing_inactive_question_reopens_approved_content(self):
        from django.contrib.admin.sites import AdminSite
        from .admin import AcademyQuizQuestionAdmin
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.create(
            slug="inactive-question-review-parent",
            title="درس تأییدشده", summary="خلاصه",
            category=AcademyContent.Category.TRAPOLOGY, body="متن",
            source_title="قانون", source_url="https://qavanin.ir/",
            author=self.author, reviewer=self.reviewer, reviewed_at=timezone.now(),
            review_status=AcademyContent.ReviewStatus.APPROVED, is_active=True,
        )
        question = AcademyQuizQuestion.objects.create(
            content=content, prompt="سؤال", options=[
                {"key": "A", "text": "الف"}, {"key": "B", "text": "ب"},
                {"key": "C", "text": "ج"}, {"key": "D", "text": "د"},
            ], correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            trap_type="legal_interpretation", is_active=False,
        )
        admin = AcademyQuizQuestionAdmin(AcademyQuizQuestion, AdminSite())
        request = self.factory.post("/admin/")
        request.user = self.reviewer
        question.prompt = "سؤال ویرایش‌شده"
        admin.save_model(request, question, None, True)

        content.refresh_from_db()
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(content.is_active)

    def test_adding_question_to_approved_content_reopens_review(self):
        from django.contrib.admin.sites import AdminSite
        from .admin import AcademyQuizQuestionAdmin
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.create(
            slug="new-question-review-parent",
            title="درس تأییدشده", summary="خلاصه",
            category=AcademyContent.Category.TRAPOLOGY, body="متن",
            source_title="قانون", source_url="https://qavanin.ir/",
            author=self.author, reviewer=self.reviewer, reviewed_at=timezone.now(),
            review_status=AcademyContent.ReviewStatus.APPROVED, is_active=True,
        )
        question = AcademyQuizQuestion(
            content=content, prompt="سؤال تازه", options=[
                {"key": "A", "text": "الف"}, {"key": "B", "text": "ب"},
                {"key": "C", "text": "ج"}, {"key": "D", "text": "د"},
            ], correct_option_key="B",
            rationales={"A": "الف", "B": "ب", "C": "ج", "D": "د"},
            trap_type="legal_interpretation", is_active=True,
        )
        admin = AcademyQuizQuestionAdmin(AcademyQuizQuestion, AdminSite())
        request = self.factory.post("/admin/")
        request.user = self.reviewer
        admin.save_model(request, question, None, False)

        content.refresh_from_db()
        question.refresh_from_db()
        self.assertFalse(question.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(content.is_active)


class AcademySeededCalculationQuestionMigrationTests(TestCase):
    def test_depreciation_sale_loss_question_is_seeded_on_the_correct_lesson(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-depreciation-revaluation-disposal-loss"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertEqual(
            content.review_status, AcademyContent.ReviewStatus.IN_REVIEW
        )
        self.assertFalse(content.is_active)

    def test_inheritance_rate_calculation_question_is_seeded_on_the_correct_lesson(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertEqual(
            content.review_status, AcademyContent.ReviewStatus.IN_REVIEW
        )
        self.assertFalse(content.is_active)


class AcademySeededCurriculumIntegrityTests(TestCase):
    def test_six_draft_lessons_have_advanced_four_option_questions(self):
        from .models import AcademyQuizQuestion

        lesson_slugs = [
            "vat-input-credit-exempt-mixed-activities",
            "vat-unprocessed-agricultural-products-processing-boundary",
            "direct-tax-depreciation-revaluation-disposal-loss",
            "direct-tax-inheritance-tax-asset-categories-and-heir-classes",
            "taxpayer-system-electronic-invoices-and-deductible-costs",
            "corporate-income-tax-rate-tax-base-and-return-deadline",
        ]
        for slug in lesson_slugs:
            with self.subTest(lesson=slug):
                content = AcademyContent.objects.get(slug=slug)
                questions = AcademyQuizQuestion.objects.filter(content=content)
                self.assertGreaterEqual(questions.count(), 4)
                self.assertFalse(content.is_active)
                self.assertNotEqual(
                    content.review_status, AcademyContent.ReviewStatus.APPROVED
                )
                for question in questions:
                    self.assertFalse(question.is_active)
                    self.assertEqual(len(question.options), 4)
                    self.assertEqual(
                        {option["key"] for option in question.options},
                        {"A", "B", "C", "D"},
                    )
                    self.assertEqual(
                        set(question.rationales), {"A", "B", "C", "D"}
                    )


class AcademyCapitalGainQuestionMigrationTests(TestCase):
    def test_short_holding_period_disables_inflation_adjustment_question_is_seeded(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=5)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertIn("۱۸ ماه", question.prompt)
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

class AcademyLossMakingCapitalGainQuestionTests(TestCase):
    def test_loss_making_entity_aggregates_full_gain_when_holding_is_at_least_two_years(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=6)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertIn("۳۰ ماه", question.prompt)
        self.assertIn("۸۰۰ میلیون ریال", question.options[1]["text"])
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

class AcademyVatCreditDistractorTests(TestCase):
    def test_mixed_activity_question_distinguishes_production_machinery_from_office_furniture(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="vat-input-credit-exempt-mixed-activities"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        options = {item["key"]: item["text"] for item in question.options}
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("۱۴۴ میلیون ریال", options["A"])
        self.assertIn("۱۲۴ میلیون ریال", options["B"])
        self.assertIn("۲۰ میلیون ریال", question.rationales["A"])
        self.assertIn("۴۰", question.rationales["B"])
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)



class AcademyAgriculturalRulingReferenceTests(TestCase):
    def test_salt_and_powdering_rulings_are_mapped_to_the_correct_decision_numbers(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="vat-unprocessed-agricultural-products-processing-boundary"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)

        self.assertIn("دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸", content.body)
        self.assertIn("طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن", content.body)
        self.assertIn("دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵", content.body)
        self.assertIn("نمک‌زنی محصولات کشاورزی", content.body)
        self.assertIn("دادنامه ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵", question.rationales["B"])
        self.assertIn("نمک‌زنی", question.rationales["B"])
        self.assertIn("دادنامه ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸", question.rationales["B"])
        self.assertIn("پودرکردن", question.rationales["B"])
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyCalculationQuestionSlugIntegrityTests(TestCase):
    """Guard against calculation seeds silently targeting obsolete lesson slugs."""
    def test_depreciation_sale_loss_calculation_is_seeded_on_the_actual_lesson(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-depreciation-revaluation-disposal-loss"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("۱۰ میلیارد ریال", question.prompt)
        self.assertIn("۰٫۸ میلیارد ریال", question.options[1]["text"])
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

    def test_inheritance_calculation_is_seeded_on_the_actual_lesson(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("۲٫۴ میلیارد ریال", question.prompt)
        self.assertIn("۲۰۴ میلیون ریال", question.options[1]["text"])
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyDepreciationSourceAuthorityTests(TestCase):
    def test_republished_law_text_is_not_mislabeled_as_a_primary_source(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="direct-tax-depreciation-revaluation-disposal-loss"
        )
        source = AcademySource.objects.get(
            content=content,
            title="قانون مالیات‌های مستقیم؛ مواد ۱۴۷ و ۱۴۹",
        )
        self.assertFalse(source.is_primary)


class AcademyInheritanceValuationDateTests(TestCase):
    def test_inheritance_calculation_states_the_statutory_valuation_dates(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertIn("سود متعلق تا تاریخ پرداخت یا ثبت انتقال", question.prompt)
        self.assertIn("بهای اعلامی سازمان امور مالیاتی", question.prompt)
        self.assertIn("در تاریخ ثبت انتقال", question.prompt)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)


class AcademyAgriculturalSourceAuthorityTests(TestCase):
    def test_republished_agricultural_law_pdf_is_not_mislabeled_as_primary(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="vat-unprocessed-agricultural-products-processing-boundary"
        )
        source = AcademySource.objects.get(
            content=content,
            title="قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰",
        )
        self.assertFalse(source.is_primary)
        self.assertIn("بازنشرشده PDF", source.notes)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyOfficialAgriculturalLawReferenceTests(TestCase):
    def test_official_dotic_law_reference_is_recorded_but_not_preapproved(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="vat-unprocessed-agricultural-products-processing-boundary"
        )
        source = AcademySource.objects.get(
            content=content,
            url="https://media.dotic.ir/uploads/org/2021/07/06/162554707135235600.pdf",
        )
        self.assertEqual(source.source_type, AcademySource.SourceType.LAW)
        self.assertFalse(source.is_primary)
        self.assertIsNone(source.effective_from)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyInheritanceTransitionDateClarityTests(TestCase):
    def test_inheritance_calculation_explicitly_uses_post_1395_death_rule(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertIn("در تاریخ ۱/۱/۱۳۹۵ یا پس از آن فوت کرده", question.prompt)
        self.assertNotIn("پس از لازم‌الاجرا شدن اصلاحیه", question.prompt)
        self.assertNotIn("۱۳۹۴/۰۴/۳۱ قانون مالیات‌های مستقیم فوت کرده", question.prompt)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyTaxpayerExpenseTransitionDateTests(TestCase):
    def test_expense_invoice_rule_is_not_applied_to_tax_year_1404(self):
        from .models import AcademyQuizQuestion, AcademySource

        content = AcademyContent.objects.get(
            slug="taxpayer-system-electronic-invoices-and-deductible-costs"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=3)
        source = AcademySource.objects.get(
            content=content,
            title="قانون مالیات بر سوداگری و سفته‌بازی؛ مواد ۱۰ و ۲۸",
        )

        self.assertIn("تبصره ۵ ماده ۲۵", content.body)
        self.assertIn("موعد بیست‌ماهه ۱۴۰۶/۰۲/۰۷", content.body)
        self.assertIn("صادرات و سود تسعیر ارز", content.body)
        self.assertIn("مشمول حکم ماده ۹", content.body)
        self.assertNotIn("تبصره ۵ ماده ۲۲", content.body)
        self.assertIsNone(content.legal_effective_date)
        self.assertIn("۱۴۰۶/۰۲/۰۷", question.prompt)
        self.assertIn("ماده ۲۵", question.prompt)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("۱۴۷ و ۱۴۸", question.rationales["B"])
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertFalse(source.is_primary)
        self.assertEqual(source.published_on.isoformat(), "2025-08-19")


class AcademyAgriculturalCircular94ScopeTests(TestCase):
    def test_circular_94_is_not_confused_with_annulled_circular_92(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="vat-unprocessed-agricultural-products-processing-boundary"
        )
        source = AcademySource.objects.get(
            content=content,
            title="بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ سازمان امور مالیاتی",
        )

        self.assertIn("موضوع بخشنامه ۲۰۰/۱۴۰۴/۹۴، ابلاغ آرای شماره ۶۲۱۸", content.body)
        self.assertIn("بخشنامه ۲۰۰/۱۴۰۴/۹۲", content.body)
        self.assertIn("از تاریخ صدور ابطال کرده است", content.body)
        self.assertNotIn(
            "این بخشنامه جایگزین بخشنامه‌های ۲۰۰/۱۴۰۴/۶۹ و ۲۰۰/۱۴۰۴/۹۲ اعلام شده است",
            content.body,
        )
        self.assertNotIn("تعاریف استانداردهای ملی مرتبط نیز ارجاع شده", content.body)
        self.assertFalse(source.is_primary)
        self.assertIsNone(source.effective_from)
        self.assertIn("متن امضاشده", source.notes)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyVatGuaranteeReleaseRulingTests(TestCase):
    def test_guarantee_release_ruling_is_limited_and_not_treated_as_general_equipment_credit(self):
        from .models import AcademySource, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="vat-input-credit-exempt-mixed-activities"
        )
        source = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰ هیأت عمومی دیوان عدالت اداری",
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)

        self.assertIn("۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰", content.body)
        self.assertIn("آزادسازی تضمین", content.body)
        self.assertIn("بند ۲ و تبصره بند ۶", content.body)
        self.assertIn("به‌خودی‌خود به معنای ابطال بند ۴", content.body)
        self.assertIn("نوع واقعی دارایی", content.body)
        self.assertFalse(source.is_primary)
        self.assertIsNone(source.effective_from)
        self.assertIn("نسخه رسمی امضاشده", source.notes)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("مبلمان", question.rationales["A"])


class AcademyVatMachineryScopeTests(TestCase):
    def test_instruction_distinguishes_production_line_machinery_from_equipment(self):
        from .models import AcademySource, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="vat-input-credit-exempt-mixed-activities"
        )
        source = AcademySource.objects.get(
            content=content,
            title="دستورالعمل شماره ۲۰۰/۱۴۰۲/۵۱۲ درباره اعتبار مالیات خرید ماشین‌آلات خطوط تولید",
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        options = {item["key"]: item["text"] for item in question.options}

        self.assertIn("تبصره همان بند", content.body)
        self.assertIn("تجهیزات", content.body)
        self.assertIn("تبصره‌های ۲ و ۳", content.body)
        self.assertIn("۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲", content.body)
        self.assertIn("۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰", content.body)
        self.assertFalse(source.is_primary)
        self.assertIn("نسخه رسمی", source.notes)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("۱۲۴ میلیون ریال", options["B"])
        self.assertIn("۲۴ میلیون ریال مازاد", options["B"])
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyArticle147ExpenseRuleCorrectionTests(TestCase):
    def test_expense_rules_are_attributed_to_the_correct_articles_and_current_threshold_is_not_omitted(self):
        from .models import AcademySource, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-depreciation-revaluation-disposal-loss"
        )
        source = AcademySource.objects.get(
            content=content,
            title="تصویب‌نامه تعدیل حدنصاب تبصره ۳ ماده ۱۴۷ به ۴۰۰ میلیون ریال",
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=1)
        base_source = AcademySource.objects.get(
            content=content,
            title="قانون مالیات‌های مستقیم؛ مواد ۱۴۷ و ۱۴۹",
        )

        self.assertIn("تبصره ۱ ماده ۱۴۸", content.body)
        self.assertIn("تبصره ۲ ماده ۱۴۷", content.body)
        self.assertIn("تبصره ۳ ماده ۱۴۷", content.body)
        self.assertIn("۴۰۰ میلیون ریال", content.body)
        self.assertIn("حدنصاب مقرر یا بیشتر", content.body)
        self.assertIn("دقیقاً به مبلغ ۴۰۰ میلیون ریال نیز مشمول", content.body)
        self.assertNotIn("از حدنصاب مقرر بیشتر است", content.body)
        self.assertIn("۱۴۰۵/۰۱/۰۱", content.body)
        self.assertNotIn("تبصره ۱ امکان پذیرش هزینه‌های دیگری", content.body)
        self.assertIn("تبصره ۱ ماده ۱۴۸", question.rationales["B"])
        self.assertIn("ماده ۱۴۸", {item["key"]: item["text"] for item in question.options}["B"])
        self.assertNotIn("ماده ۱۴۷", {item["key"]: item["text"] for item in question.options}["B"])
        self.assertFalse(base_source.is_primary)
        self.assertFalse(source.is_primary)
        self.assertIsNone(source.effective_until)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyDepreciationSaleBasisPrecisionTests(TestCase):
    def test_sale_loss_question_states_pre_revaluation_book_value_explicitly(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-depreciation-revaluation-disposal-loss"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertIn("ارزش دفتری دارایی بدون اعمال تجدید ارزیابی ۴ میلیارد ریال", question.prompt)
        self.assertIn("طبق جداول و مقررات مالیاتی نیز قابل قبول", question.prompt)
        self.assertIn("۴ منهای ۳٫۲", question.explanation)
        self.assertIn("۰٫۸ میلیارد ریال", question.explanation)
        self.assertEqual(question.correct_option_key, "B")
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)


class AcademyInheritanceArticle26AndTaxBaseTests(TestCase):
    def test_debt_deduction_timing_and_article17_tax_bases_are_separated(self):
        from datetime import date
        from .models import AcademySource, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        ruling = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۳۳۱۳۹۰۰۰۰۴۹۵۷۵۴ درباره تفکیک مأخذ ماده ۱۷ و کسر دیون ماده ۲۶",
        )
        brochure = AcademySource.objects.get(
            content=content,
            title="راهنمای سازمان امور مالیاتی درباره اظهارنامه و کسر دیون موضوع ماده ۲۶",
        )

        self.assertIn("ظرف یک سال از تاریخ فوت", content.body)
        self.assertIn("ارزش روز ماترک در زمان فوت", content.body)
        self.assertIn("مأخذ مالیات نهایی هر دارایی", content.body)
        self.assertIn("بند ۶ ماده ۱۷", content.body)
        self.assertIn("هیچ دین محقق", question.prompt)
        self.assertIn("با احتساب سود متعلق تا تاریخ پرداخت یا ثبت انتقال", question.prompt)
        self.assertIn("بهای اعلامی سازمان امور مالیاتی", question.prompt)
        self.assertIn("در تاریخ ثبت انتقال", question.prompt)
        self.assertIn("۲۰۴ میلیون ریال", question.explanation)
        self.assertEqual(ruling.source_type, "ruling")
        self.assertFalse(ruling.is_primary)
        self.assertEqual(ruling.published_on, date(2024, 5, 20))
        self.assertIn("نسخه رسمی دادنامه", ruling.notes)
        self.assertFalse(brochure.is_primary)
        self.assertIn("مستقیماً از دامنه سازمان دریافت شده", brochure.notes)
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyTaxpayerCircular32ScopeAndPenaltyTests(TestCase):
    def test_circular_32_distinguishes_articles_22_a_b_p_and_partial_use(self):
        from datetime import date
        from .models import AcademySource, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="taxpayer-system-electronic-invoices-and-deductible-costs"
        )
        source = AcademySource.objects.get(
            content=content,
            title="بخشنامه شماره ۲۰۰/۱۴۰۵/۳۲ سازمان امور مالیاتی",
        )
        questions = {
            q.position: q
            for q in AcademyQuizQuestion.objects.filter(
                content=content, position__in=[4, 5, 6]
            )
        }

        self.assertIn("بند «الف» ماده ۲۲", content.body)
        self.assertIn("بندهای «ب» و «پ» ماده ۲۲", content.body)
        self.assertIn("جریمه بند «ب»", content.body)
        self.assertIn("بند «پ» ماده ۲۲", content.body)
        self.assertIn("بخشی از فروش", content.body)
        self.assertIn("در اظهارنامه عملکرد همان سال", content.body)
        self.assertIn("مکلف به رعایت تکالیف بوده", content.body)
        self.assertIn("حافظه مالیاتی متعلق به دیگری", content.body)
        self.assertIn("تبصره ۳ ماده ۲۲**", content.body)
        self.assertIn("مبالغ ثابت متناسب با نرخ تورم سالانه", content.body)

        self.assertEqual(source.source_type, AcademySource.SourceType.CIRCULAR)
        self.assertEqual(source.published_on, date(2026, 7, 14))
        self.assertIsNone(source.effective_from)
        self.assertFalse(source.is_primary)
        self.assertIn("نسخه رسمی ابلاغی", source.notes)

        self.assertEqual(set(questions), {4, 5, 6})
        self.assertEqual(questions[4].correct_option_key, "B")
        self.assertIn("تبصره ۳ ماده ۲۲", questions[4].explanation)
        self.assertIn("تبصره ۳ ماده ۲۲", questions[4].rationales["B"])
        self.assertEqual(questions[5].correct_option_key, "C")
        self.assertEqual(questions[6].correct_option_key, "B")
        for question in questions.values():
            self.assertEqual(len(question.options), 4)
            self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
            self.assertEqual(question.difficulty, "advanced")
            self.assertFalse(question.is_active)

        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)
        self.assertIsNone(content.legal_effective_date)


class AcademyVatRulingScopeAndPrimarySourceTests(TestCase):
    def test_article8_and_two_guarantee_rulings_are_cited_without_overgeneralizing_equipment_credit(self):
        from datetime import date
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="vat-input-credit-exempt-mixed-activities"
        )
        law = AcademySource.objects.get(
            content=content,
            title="قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰؛ ماده ۸ و تبصره‌های ۲ تا ۵",
        )
        old_ruling = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ هیأت عمومی دیوان عدالت اداری",
        )
        new_ruling = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰ هیأت عمومی دیوان عدالت اداری",
        )

        self.assertIn("دام استنادی در دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰", content.body)
        self.assertIn("موضوع خواسته و منطوق ابطال", content.body)
        self.assertIn("بند ۴ دستورالعمل را ابطال نکرده", content.body)
        self.assertIn("هر نوع تجهیز یا لوازم جانبی", content.body)
        self.assertIn("تبصره بند ۴ دستورالعمل", content.body)

        self.assertEqual(law.source_type, AcademySource.SourceType.LAW)
        self.assertEqual(law.published_on, date(2021, 7, 4))
        self.assertEqual(law.effective_from, date(2022, 1, 3))
        self.assertFalse(law.is_primary)
        self.assertIn("timeout", law.notes)

        self.assertEqual(old_ruling.source_type, AcademySource.SourceType.RULING)
        self.assertEqual(old_ruling.published_on, date(2022, 11, 8))
        self.assertFalse(old_ruling.is_primary)
        self.assertIn("حکم عام درباره همه تجهیزات", old_ruling.notes)

        self.assertFalse(new_ruling.is_primary)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyCapitalGainsTransitionTimingTests(TestCase):
    def test_article28_is_not_misread_as_deferring_all_article105_amendments(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        source = AcademySource.objects.get(
            content=content,
            title="قانون مالیات بر سوداگری و سفته‌بازی مصوب ۱۴۰۴/۰۴/۰۸؛ ماده ۲۰ و ماده ۲۸",
        )

        self.assertIn("ماده ۲۸ را با ماده ۲۰ خلط نکنید", content.body)
        self.assertIn("ماده ۱۰ همان قانون", content.body)
        self.assertIn("ماده ۱۰۵ قانون مالیات", content.body)
        self.assertIn("ماده ۱۰ قانون مالیات بر سوداگری است", content.body)
        self.assertIn("استقرار بستر اجرایی ماده ۱۶ مکرر", content.body)
        self.assertIn("اولین انتقال آنها تا چهار سال پس از استقرار بستر", content.body)
        self.assertIn("تاریخ انتشار رسمی و لازم‌الاجرا شدن قانون", content.body)

        self.assertEqual(source.source_type, AcademySource.SourceType.LAW)
        self.assertIsNone(source.published_on)
        self.assertIsNone(source.effective_from)
        self.assertFalse(source.is_primary)
        self.assertIn("تاریخ انتشار رسمی و لازم‌الاجرا شدن", source.notes)
        self.assertTrue(source.url.endswith(".pdf"))
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyArticle105RateReductionTests(TestCase):
    def test_rate_reduction_is_based_on_declared_taxable_income_and_conditions(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="corporate-income-tax-rate-tax-base-and-return-deadline"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=7)

        self.assertIn("تبصره‌های ۶ و ۷ ماده ۱۰۵", content.body)
        self.assertIn("درآمد ابرازی مشمول مالیات", content.body)
        article105_section = content.body.split(
            "### ۱۰. نرخ ۲۵ درصد همیشه نرخ نهایی نیست؛ تبصره‌های ۶ و ۷ ماده ۱۰۵",
            1,
        )[1]
        self.assertIn("تسویه بدهی مالیات بر درآمد (عملکرد) سال قبل", article105_section)
        self.assertIn("جرایم متعلق با منشأ همان بدهی", article105_section)
        self.assertNotIn("تسویه بدهی مالیاتی سال قبل", article105_section)
        self.assertEqual(question.correct_option_key, "A")
        self.assertIn("۲٫۶ میلیارد ریال", question.prompt)
        self.assertIn("بدهی مالیات بر درآمد (عملکرد) سال قبل", question.prompt)
        self.assertIn("جرایم متعلق با منشأ همان بدهی", question.prompt)
        self.assertIn("اظهارنامه عملکرد سال جاری نیز در مهلت اعلامی سازمان", question.prompt)
        self.assertNotIn("بدهی مالیاتی سال قبل به‌طور کامل تسویه شده", question.prompt)
        self.assertIn("۳۰ درصد", question.rationales["A"])
        self.assertIn("۲۲ درصد", question.options[0]["text"])
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyTaxpayerCircular32PdfCopyTests(TestCase):
    def test_pdf_copy_is_traceable_but_not_misclassified_as_primary_source(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="taxpayer-system-electronic-invoices-and-deductible-costs"
        )
        source = AcademySource.objects.get(
            content=content,
            title="نسخه PDF سه‌صفحه‌ای بخشنامه ۲۰۰/۱۴۰۵/۳۲؛ پیوست بازنشر ثانویه",
        )

        self.assertEqual(source.source_type, AcademySource.SourceType.CIRCULAR)
        self.assertIn("api.gzita.com/api/v1/legal/attachments/tax-27/download", source.url)
        self.assertIsNone(source.published_on)
        self.assertIsNone(source.effective_from)
        self.assertFalse(source.is_primary)
        self.assertIn("تاریخ درج‌شده در بخش گردش/توزیع اداری", source.notes)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyTaxpayerBankTransferYearEndRuleTests(TestCase):
    def test_amended_transfer_deadline_is_distinct_from_timely_return_rule(self):
        from .models import AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="taxpayer-system-electronic-invoices-and-deductible-costs"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=7)

        self.assertIn("تا قبل از انتهای سال مالی مربوطه", content.body)
        self.assertIn("تا انتهای مهلت پرداخت مالیات هر دوره مالیاتی مربوط", content.body)
        self.assertIn("تبصره ۳ الحاقی بند ۶", content.body)
        self.assertIn("انتقال عین وجوه", content.body)
        self.assertEqual(question.correct_option_key, "B")
        self.assertIn("تبصره ۲", question.rationales["B"])
        self.assertIn("تبصره ۳", question.rationales["B"])
        self.assertEqual(len(question.options), 4)
        self.assertEqual(set(question.rationales), {"A", "B", "C", "D"})
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)


class AcademyAgriculturalIndividualRulingSourceTests(TestCase):
    def test_each_agricultural_ruling_has_its_own_secondary_source_record(self):
        from .models import AcademySource

        content = AcademyContent.objects.get(
            slug="vat-unprocessed-agricultural-products-processing-boundary"
        )
        processing_ruling = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ هیأت عمومی؛ طعم‌دارکردن با افزودنی، خردکردن و پودرکردن",
        )
        salting_ruling = AcademySource.objects.get(
            content=content,
            title="دادنامه ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ هیأت عمومی؛ نمک‌زنی محصولات کشاورزی",
        )

        self.assertEqual(processing_ruling.source_type, AcademySource.SourceType.RULING)
        self.assertIn("۲۰۰/۱۴۰۳/۱۶", processing_ruling.citation)
        self.assertIn("خردکردن و پودرکردن", processing_ruling.title)
        self.assertEqual(salting_ruling.source_type, AcademySource.SourceType.RULING)
        self.assertIn("۲۱۲/۱۷۱۱۲/ص", salting_ruling.citation)
        self.assertIn("نمک‌زنی", salting_ruling.title)

        for source in (processing_ruling, salting_ruling):
            self.assertFalse(source.is_primary)
            self.assertIsNone(source.published_on)
            self.assertIsNone(source.effective_from)
            self.assertIn("نسخه رسمی دادنامه", source.notes)

        self.assertFalse(content.is_active)
        self.assertEqual(content.review_status, AcademyContent.ReviewStatus.IN_REVIEW)

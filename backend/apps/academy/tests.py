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
        self.assertTrue(sections[str(self.premium_section.id)]["locked"])

    def test_legacy_lesson_routes_keep_subscription_gate(self):
        free_lessons = self.client.get(
            f"/api/v1/academy/sections/{self.free_section.id}/lessons/"
        )
        self.assertEqual(free_lessons.status_code, 200)
        self.assertEqual(free_lessons.data["lessons"][0]["id"], str(self.lesson.id))

        premium_lessons = self.client.get(
            f"/api/v1/academy/sections/{self.premium_section.id}/lessons/"
        )
        self.assertEqual(premium_lessons.status_code, 403)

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

    def test_unapproved_active_content_is_not_listed_or_retrievable(self):
        content = AcademyContent.objects.create(
            slug="unreviewed-tax-trap",
            title="محتوای بازبینی‌نشده",
            summary="نباید منتشر شود",
            category=AcademyContent.Category.TRAPOLOGY,
            body="متن پیش‌نویس",
            source_title="منبع رسمی",
            source_url="https://regulation.tax.gov.ir/",
            is_active=False,
        )
        listing = self.client.get("/api/v1/academy/content/")
        self.assertEqual(listing.status_code, 200)
        self.assertNotIn(content.slug, [item["slug"] for item in listing.data["results"]])
        detail = self.client.get(f"/api/v1/academy/content/{content.slug}/")
        self.assertEqual(detail.status_code, 404)

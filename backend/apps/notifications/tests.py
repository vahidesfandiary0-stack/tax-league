from datetime import timedelta

from django.contrib import admin
from django.contrib.auth import get_user_model
from django.test import RequestFactory
from django.utils import timezone
from rest_framework.test import APITestCase

from apps.exams.models import Exam
from .admin import ShowcaseSlideAdmin
from .models import ShowcaseSlide


class ShowcaseSlideApiTests(APITestCase):
    def setUp(self):
        ShowcaseSlide.objects.all().delete()
        self.user = get_user_model().objects.create_user(phone_number="09120000001")
        self.url = "/api/v1/notifications/showcase/"

    def test_showcase_requires_authentication(self):
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 401)

    def test_authenticated_user_receives_founder_logo_and_countdown_in_admin_order(self):
        now = timezone.now()
        founder = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.FOUNDER,
            title="بنیانگذار لیگ : وحید اسفندیاری نژاد",
            body="حسابرس ارشد مالیاتی استان خوزستان",
            duration_seconds=6,
            sort_order=0,
        )
        logo = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.LOGO,
            title="لوگوی لیگ",
            body="رقابت کن، رتبه بگیر، نخبه شو!",
            sort_order=1,
        )
        countdown = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN,
            title="شمارش معکوس آزمون رسمی",
            image_url="https://cdn.example.test/countdown.png",
            duration_seconds=11,
            sort_order=2,
        )
        later = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.ADVERTISEMENT,
            title="تبلیغ آینده",
            starts_at=now + timedelta(hours=1),
            sort_order=3,
        )
        inactive = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.MESSAGE,
            title="غیرفعال",
            is_active=False,
            sort_order=4,
        )
        exam = Exam.objects.create(
            title="آزمون رسمی آینده",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            max_attempts=1,
            starts_at=now + timedelta(hours=2),
            ends_at=now + timedelta(hours=3),
            status=Exam.Status.PUBLISHED,
            counts_for_league=True,
            requires_purchase=False,
            price_irr=0,
        )
        self.client.force_authenticate(user=self.user)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, 200)
        self.assertEqual([item["id"] for item in response.data], [founder.pk, logo.pk, countdown.pk])
        self.assertEqual(response.data[0]["kind"], ShowcaseSlide.Kind.FOUNDER)
        self.assertEqual(response.data[0]["title"], "بنیانگذار لیگ : وحید اسفندیاری نژاد")
        self.assertEqual(response.data[0]["body"], "حسابرس ارشد مالیاتی استان خوزستان")
        self.assertEqual(response.data[1]["kind"], ShowcaseSlide.Kind.LOGO)
        self.assertEqual(response.data[2]["kind"], ShowcaseSlide.Kind.EXAM_COUNTDOWN)
        self.assertEqual(response.data[2]["target_at"], exam.starts_at)
        self.assertEqual(response.data[2]["countdown_phase"], "starting")
        self.assertEqual(response.data[2]["exam_title"], exam.title)
        self.assertEqual(response.data[2]["image_url"], "https://cdn.example.test/countdown.png")
        self.assertNotIn(later.pk, [item["id"] for item in response.data])
        self.assertNotIn(inactive.pk, [item["id"] for item in response.data])

    def test_countdown_slide_is_hidden_without_published_official_exam(self):
        founder = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.FOUNDER,
            title="بنیانگذار لیگ : وحید اسفندیاری نژاد",
            body="حسابرس ارشد مالیاتی استان خوزستان",
            sort_order=0,
        )
        logo = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.LOGO,
            title="لوگوی لیگ",
            sort_order=1,
        )
        ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN,
            title="شمارش معکوس",
            sort_order=2,
        )
        self.client.force_authenticate(user=self.user)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, 200)
        self.assertEqual([item["id"] for item in response.data], [founder.pk, logo.pk])

    def test_all_slide_kinds_follow_admin_configured_order(self):
        now = timezone.now()
        ad = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.ADVERTISEMENT,
            title="تبلیغ مدیریتی",
            sort_order=0,
        )
        countdown = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN,
            title="شمارش معکوس",
            sort_order=1,
        )
        logo = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.LOGO,
            title="لوگوی لیگ",
            sort_order=100,
        )
        founder = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.FOUNDER,
            title="بنیانگذار لیگ : وحید اسفندیاری نژاد",
            body="حسابرس ارشد مالیاتی استان خوزستان",
            sort_order=200,
        )
        Exam.objects.create(
            title="آزمون رسمی آینده",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            max_attempts=1,
            starts_at=now + timedelta(hours=1),
            ends_at=now + timedelta(hours=2),
            status=Exam.Status.PUBLISHED,
            counts_for_league=True,
            requires_purchase=False,
            price_irr=0,
        )
        self.client.force_authenticate(user=self.user)
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(
            [item["id"] for item in response.data],
            [ad.pk, countdown.pk, logo.pk, founder.pk],
        )

    def test_staff_manager_can_manage_all_showcase_slides(self):
        manager = get_user_model().objects.create_user(
            phone_number="09120000002",
            is_staff=True,
        )
        request = RequestFactory().get("/admin/notifications/showcaseslide/")
        request.user = manager
        model_admin = ShowcaseSlideAdmin(ShowcaseSlide, admin.site)

        self.assertTrue(model_admin.has_module_permission(request))
        self.assertTrue(model_admin.has_view_permission(request))
        self.assertTrue(model_admin.has_add_permission(request))
        self.assertTrue(model_admin.has_change_permission(request))
        self.assertTrue(model_admin.has_delete_permission(request))

    def test_superuser_can_manage_all_showcase_slides(self):
        owner = get_user_model().objects.create_superuser(
            phone_number="09120000003",
            password="test-only-password",
        )
        request = RequestFactory().get("/admin/notifications/showcaseslide/")
        request.user = owner
        model_admin = ShowcaseSlideAdmin(ShowcaseSlide, admin.site)

        self.assertTrue(model_admin.has_module_permission(request))
        self.assertTrue(model_admin.has_view_permission(request))
        self.assertTrue(model_admin.has_add_permission(request))
        self.assertTrue(model_admin.has_change_permission(request))
        self.assertTrue(model_admin.has_delete_permission(request))
        editable_fields = {
            field
            for section in model_admin.fieldsets
            for field in section[1]["fields"]
        }
        self.assertTrue({
            "kind", "title", "body", "image", "image_url",
            "is_active", "sort_order", "duration_seconds",
            "starts_at", "ends_at",
        }.issubset(editable_fields))

    def test_authenticated_user_can_receive_empty_successful_list(self):
        self.client.force_authenticate(user=self.user)
        response = self.client.get(self.url)
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data, [])

    def test_new_admin_slides_default_after_the_three_standard_positions(self):
        slide = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.ADVERTISEMENT,
            title="تبلیغ جدید",
        )
        self.assertEqual(slide.sort_order, 3)

    def test_uploaded_showcase_images_are_readable_by_read_only_media_server(self):
        storage = ShowcaseSlide._meta.get_field("image").storage
        self.assertEqual(storage.file_permissions_mode, 0o644)
        self.assertEqual(storage.directory_permissions_mode, 0o755)

    def test_paid_night_exam_does_not_make_countdown_visible(self):
        now = timezone.now()
        founder = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.FOUNDER,
            title="بنیانگذار لیگ : وحید اسفندیاری نژاد",
            body="حسابرس ارشد مالیاتی استان خوزستان",
            sort_order=0,
        )
        logo = ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.LOGO, sort_order=1
        )
        ShowcaseSlide.objects.create(
            kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN, sort_order=2
        )
        Exam.objects.create(
            title="آزمون پولی",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            max_attempts=1,
            starts_at=now + timedelta(hours=1),
            ends_at=now + timedelta(hours=2),
            status=Exam.Status.PUBLISHED,
            counts_for_league=True,
            requires_purchase=False,
            price_irr=500000,
        )
        self.client.force_authenticate(user=self.user)

        response = self.client.get(self.url)

        self.assertEqual(response.status_code, 200)
        self.assertEqual([item["id"] for item in response.data], [founder.pk, logo.pk])

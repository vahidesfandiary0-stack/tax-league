import uuid

from django.core.exceptions import ValidationError
from django.db import models
from django.db.models import Q


class Course(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    title = models.CharField(max_length=200)
    slug = models.SlugField(max_length=220, unique=True)
    description = models.TextField(blank=True)
    cover_image_url = models.URLField(blank=True)
    is_published = models.BooleanField(default=False, db_index=True)
    position = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["position", "created_at"]

    def __str__(self):
        return self.title


class Section(models.Model):
    class AccessLevel(models.TextChoices):
        FREE = "free", "رایگان"
        PREMIUM = "premium", "اشتراکی"

    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    course = models.ForeignKey(
        Course, on_delete=models.CASCADE, related_name="sections"
    )
    title = models.CharField(max_length=200)
    description = models.TextField(blank=True)
    access_level = models.CharField(
        max_length=10, choices=AccessLevel.choices, default=AccessLevel.FREE
    )
    position = models.PositiveIntegerField()
    is_published = models.BooleanField(default=False, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["position", "created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["course", "position"],
                name="academy_section_course_position_uniq",
            ),
            models.CheckConstraint(
                condition=(
                    Q(position__in=[1, 2], access_level="free")
                    | Q(position__in=[3, 4, 5, 6], access_level="premium")
                ),
                name="academy_section_access_by_position_chk",
            ),
        ]

    def clean(self):
        if self.position not in (1, 2, 3, 4, 5, 6):
            raise ValidationError({"position": "شماره بخش باید بین ۱ تا ۶ باشد."})
        expected = self.AccessLevel.FREE if self.position in (1, 2) else self.AccessLevel.PREMIUM
        if self.access_level != expected:
            raise ValidationError({"access_level": "بخش‌های ۱ و ۲ رایگان و بخش‌های ۳ تا ۶ اشتراکی هستند."})

    def __str__(self):
        return f"{self.course.title} · {self.title}"


class Lesson(models.Model):
    id = models.UUIDField(primary_key=True, default=uuid.uuid4, editable=False)
    section = models.ForeignKey(
        Section, on_delete=models.CASCADE, related_name="lessons"
    )
    title = models.CharField(max_length=250)
    summary = models.TextField(blank=True)
    content = models.TextField(blank=True)
    video_url = models.URLField(blank=True)
    duration_minutes = models.PositiveSmallIntegerField(default=0)
    position = models.PositiveIntegerField(default=0)
    is_published = models.BooleanField(default=False, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["position", "created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["section", "position"],
                name="academy_lesson_section_position_uniq",
            )
        ]

    def __str__(self):
        return self.title


class AcademyContent(models.Model):
    class Category(models.TextChoices):
        FOUNDATIONS = "foundations", "مبانی تخصصی"
        TRAPOLOGY = "trapology", "تله‌شناسی"
        CASE_STUDY = "case_study", "تحلیل پرونده"
        CHECKLIST = "checklist", "چک‌لیست و مرور"

    slug = models.SlugField(max_length=160, unique=True)
    title = models.CharField(max_length=200)
    summary = models.CharField(max_length=500)
    category = models.CharField(max_length=24, choices=Category.choices)
    body = models.TextField()
    source_title = models.CharField(max_length=300)
    source_url = models.URLField(max_length=1500)
    legal_effective_date = models.DateField(null=True, blank=True)
    is_exclusive = models.BooleanField(default=True)
    is_active = models.BooleanField(default=False)
    sort_order = models.PositiveSmallIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["sort_order", "-updated_at", "pk"]
        verbose_name = "محتوای آکادمی"
        verbose_name_plural = "محتواهای آکادمی"

    def clean(self):
        super().clean()
        if not (self.source_title or "").strip() or not (self.source_url or "").strip():
            raise ValidationError("عنوان و پیوند منبع معتبر برای محتوای آموزشی الزامی است.")
        if self.is_active and not (self.body or "").strip():
            raise ValidationError("محتوای خالی قابل انتشار نیست.")

    def __str__(self):
        return self.title

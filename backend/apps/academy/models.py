import uuid

from django.conf import settings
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
    class ReviewStatus(models.TextChoices):
        DRAFT = "draft", "پیش‌نویس"
        IN_REVIEW = "in_review", "در انتظار بازبینی"
        APPROVED = "approved", "تأییدشده"
        REJECTED = "rejected", "ردشده"

    class Confidence(models.TextChoices):
        HIGH = "high", "اطمینان بالا"
        MEDIUM = "medium", "اطمینان متوسط"
        LOW = "low", "نیازمند بررسی بیشتر"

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
    trap_type = models.CharField(max_length=120, blank=True)
    learning_objectives = models.JSONField(default=list, blank=True)
    review_status = models.CharField(
        max_length=12, choices=ReviewStatus.choices, default=ReviewStatus.DRAFT, db_index=True
    )
    confidence = models.CharField(
        max_length=8, choices=Confidence.choices, default=Confidence.MEDIUM
    )
    author = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name="authored_academy_contents"
    )
    reviewer = models.ForeignKey(
        settings.AUTH_USER_MODEL, null=True, blank=True,
        on_delete=models.SET_NULL, related_name="reviewed_academy_contents"
    )
    reviewed_at = models.DateTimeField(null=True, blank=True)
    review_notes = models.TextField(blank=True)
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
        if self.is_active and self.review_status != self.ReviewStatus.APPROVED:
            raise ValidationError("فقط محتوای تأییدشده قابل انتشار است.")
        if self.is_active and not (self.body or "").strip():
            raise ValidationError("محتوای خالی قابل انتشار نیست.")
        if not isinstance(self.learning_objectives, list):
            raise ValidationError({"learning_objectives": "اهداف یادگیری باید به‌صورت فهرست ثبت شوند."})

    def __str__(self):
        return self.title



class AcademySource(models.Model):
    class SourceType(models.TextChoices):
        LAW = "law", "قانون"
        BYLAW = "bylaw", "آیین‌نامه"
        CIRCULAR = "circular", "بخشنامه"
        RULING = "ruling", "رأی یا نظریه"
        OTHER = "other", "سایر منابع"

    content = models.ForeignKey(
        AcademyContent, on_delete=models.CASCADE, related_name="sources"
    )
    source_type = models.CharField(max_length=12, choices=SourceType.choices)
    title = models.CharField(max_length=300)
    citation = models.CharField(max_length=300, blank=True)
    url = models.URLField(max_length=1500)
    published_on = models.DateField(null=True, blank=True)
    effective_from = models.DateField(null=True, blank=True)
    effective_until = models.DateField(null=True, blank=True)
    is_primary = models.BooleanField(default=False)
    notes = models.TextField(blank=True)
    position = models.PositiveSmallIntegerField(default=0)

    class Meta:
        ordering = ["position", "-is_primary", "pk"]

    def clean(self):
        super().clean()
        if self.effective_from and self.effective_until and self.effective_until < self.effective_from:
            raise ValidationError({"effective_until": "پایان اعتبار نمی‌تواند قبل از شروع اعتبار باشد."})

    def __str__(self):
        return self.title

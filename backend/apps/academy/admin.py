from django.contrib import admin
from django.core.exceptions import ValidationError
from django.utils import timezone

from .models import (
    AcademyContent, AcademySource, AcademyQuizQuestion, AcademyQuizAttempt,
    AcademyQuizAnswer, Course, Lesson, Section,
)


class SectionInline(admin.TabularInline):
    model = Section
    extra = 0
    show_change_link = True


class LessonInline(admin.TabularInline):
    model = Lesson
    extra = 0
    show_change_link = True


@admin.register(Course)
class CourseAdmin(admin.ModelAdmin):
    list_display = ("title", "slug", "is_published", "position", "updated_at")
    list_filter = ("is_published",)
    search_fields = ("title", "description")
    ordering = ("position",)
    inlines = (SectionInline,)


@admin.register(Section)
class SectionAdmin(admin.ModelAdmin):
    list_display = ("title", "course", "access_level", "is_published", "position")
    list_filter = ("access_level", "is_published", "course")
    search_fields = ("title", "description", "course__title")
    ordering = ("course", "position")
    inlines = (LessonInline,)


@admin.register(Lesson)
class LessonAdmin(admin.ModelAdmin):
    list_display = ("title", "section", "is_published", "position", "duration_minutes")
    list_filter = ("is_published", "section__course")
    search_fields = ("title", "summary", "content")
    ordering = ("section", "position")


class AcademySourceInline(admin.TabularInline):
    model = AcademySource
    extra = 0


@admin.register(AcademyContent)
class AcademyContentAdmin(admin.ModelAdmin):
    list_display = (
        "title", "category", "review_status", "confidence",
        "is_exclusive", "is_active", "sort_order", "updated_at",
    )
    # Publication is deliberately excluded: it must pass through save_model review checks.
    list_editable = ("is_exclusive", "sort_order")
    list_filter = ("category", "review_status", "confidence", "is_exclusive", "is_active")
    search_fields = ("title", "summary", "body", "source_title")
    ordering = ("sort_order", "-updated_at")
    readonly_fields = ("created_at", "updated_at", "reviewed_at", "author")
    inlines = (AcademySourceInline,)
    fieldsets = (
        ("محتوا", {"fields": ("slug", "title", "summary", "category", "body", "trap_type", "learning_objectives")}),
        ("منبع و اعتبار", {"fields": ("source_title", "source_url", "legal_effective_date")}),
        ("بازبینی علمی و حقوقی", {"fields": ("review_status", "confidence", "author", "reviewer", "reviewed_at", "review_notes")}),
        ("دسترسی و انتشار", {"fields": ("is_exclusive", "is_active", "sort_order")}),
        ("سوابق", {"fields": ("created_at", "updated_at")}),
    )

    def save_model(self, request, obj, form, change):
        if not change:
            obj.author = request.user
            obj.reviewer = None
            obj.reviewed_at = None
            obj.is_active = False
            if obj.review_status == AcademyContent.ReviewStatus.APPROVED:
                obj.review_status = AcademyContent.ReviewStatus.DRAFT
        else:
            previous = AcademyContent.objects.get(pk=obj.pk)
            # Keep the pre-edit legal-source state on this request's model
            # instance, not on the shared ModelAdmin object.
            obj._academy_source_snapshot = list(
                previous.sources.order_by("pk").values_list(
                    "pk", "source_type", "title", "citation", "url",
                    "published_on", "effective_from", "effective_until",
                    "is_primary", "notes", "position",
                )
            )
            if previous.author_id is None:
                # Legacy/imported material must acquire an author before review.
                obj.author = request.user
                obj.review_status = AcademyContent.ReviewStatus.IN_REVIEW
                obj.reviewer = None
                obj.reviewed_at = None
                obj.is_active = False
            elif obj.review_status == AcademyContent.ReviewStatus.APPROVED:
                # Approval is a separate action: editing content and approving it
                # in the same save is not an independent review.
                content_fields = (
                    "title", "summary", "category", "body", "source_title",
                    "source_url", "legal_effective_date", "trap_type",
                    "learning_objectives", "confidence",
                )
                changed_content = any(
                    getattr(previous, field) != getattr(obj, field)
                    for field in content_fields
                )
                if (
                    previous.review_status != AcademyContent.ReviewStatus.IN_REVIEW
                    or changed_content
                    or previous.author_id == request.user.id
                ):
                    obj.review_status = AcademyContent.ReviewStatus.IN_REVIEW
                    obj.reviewer = None
                    obj.reviewed_at = None
                    obj.is_active = False
                else:
                    obj.reviewer = request.user
                    obj.reviewed_at = timezone.now()
            else:
                obj.is_active = False
                if obj.review_status == AcademyContent.ReviewStatus.IN_REVIEW:
                    obj.reviewer = None
                    obj.reviewed_at = None
                elif obj.review_status == AcademyContent.ReviewStatus.REJECTED:
                    obj.reviewer = request.user
                    obj.reviewed_at = timezone.now()

        obj.full_clean()
        super().save_model(request, obj, form, change)

    def save_related(self, request, form, formsets, change):
        super().save_related(request, form, formsets, change)
        if change and form.instance.review_status == AcademyContent.ReviewStatus.APPROVED:
            previous_sources = getattr(form.instance, "_academy_source_snapshot", None)
            if previous_sources is not None:
                current_sources = list(
                    form.instance.sources.order_by("pk").values_list(
                        "pk", "source_type", "title", "citation", "url",
                        "published_on", "effective_from", "effective_until",
                        "is_primary", "notes", "position",
                    )
                )
                if current_sources != previous_sources:
                    # An approval cannot include unreviewed source edits.
                    form.instance.review_status = AcademyContent.ReviewStatus.IN_REVIEW
                    form.instance.is_active = False
                    form.instance.reviewer = None
                    form.instance.reviewed_at = None
                    form.instance.save(update_fields=(
                        "review_status", "is_active", "reviewer", "reviewed_at", "updated_at"
                    ))
        if hasattr(form.instance, "_academy_source_snapshot"):
            delattr(form.instance, "_academy_source_snapshot")

    def has_module_permission(self, request):
        return request.user.is_superuser

    def has_view_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_add_permission(self, request):
        return request.user.is_superuser

    def has_change_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_delete_permission(self, request, obj=None):
        return request.user.is_superuser


@admin.register(AcademyQuizQuestion)
class AcademyQuizQuestionAdmin(admin.ModelAdmin):
    list_display = ("content", "position", "trap_type", "difficulty", "is_active", "updated_at")
    list_filter = ("trap_type", "difficulty", "is_active", "content__category")
    search_fields = ("prompt", "content__title")
    ordering = ("content", "position")
    readonly_fields = ("created_at", "updated_at")

    def save_model(self, request, obj, form, change):
        previous = None
        if change:
            previous = AcademyQuizQuestion.objects.get(pk=obj.pk)
            question_fields = (
                "content_id", "prompt", "options", "correct_option_key",
                "rationales", "explanation", "trap_type", "difficulty", "position",
            )
            changed_question = any(
                getattr(previous, field) != getattr(obj, field)
                for field in question_fields
            )
            if changed_question:
                # Any edited or moved question must be reviewed again before it is active.
                obj.is_active = False
                affected_content_ids = {previous.content_id, obj.content_id}
                for content in AcademyContent.objects.filter(pk__in=affected_content_ids):
                    if content.review_status == AcademyContent.ReviewStatus.APPROVED:
                        content.review_status = AcademyContent.ReviewStatus.IN_REVIEW
                        content.is_active = False
                        content.reviewer = None
                        content.reviewed_at = None
                        content.save(update_fields=(
                            "review_status", "is_active", "reviewer", "reviewed_at", "updated_at"
                        ))
        else:
            # New questions are always staged inactive and reopen editorial review
            # when appended to an already approved lesson.
            obj.is_active = False
            content = AcademyContent.objects.get(pk=obj.content_id)
            if content.review_status == AcademyContent.ReviewStatus.APPROVED:
                content.review_status = AcademyContent.ReviewStatus.IN_REVIEW
                content.is_active = False
                content.reviewer = None
                content.reviewed_at = None
                content.save(update_fields=(
                    "review_status", "is_active", "reviewer", "reviewed_at", "updated_at"
                ))

        if obj.is_active:
            content = AcademyContent.objects.filter(
                pk=obj.content_id,
                is_active=True,
                review_status=AcademyContent.ReviewStatus.APPROVED,
            ).exists()
            if not content:
                obj.is_active = False

        obj.full_clean()
        super().save_model(request, obj, form, change)

    def _reopen_parent_lessons(self, content_ids):
        # Removing a question changes the approved learning assessment just as
        # editing one does; force a fresh independent review before publication.
        AcademyContent.objects.filter(
            pk__in=set(content_ids),
            review_status=AcademyContent.ReviewStatus.APPROVED,
        ).update(
            review_status=AcademyContent.ReviewStatus.IN_REVIEW,
            is_active=False,
            reviewer=None,
            reviewed_at=None,
            updated_at=timezone.now(),
        )

    def delete_model(self, request, obj):
        self._reopen_parent_lessons([obj.content_id])
        super().delete_model(request, obj)

    def delete_queryset(self, request, queryset):
        content_ids = queryset.values_list("content_id", flat=True).distinct()
        self._reopen_parent_lessons(content_ids)
        super().delete_queryset(request, queryset)

    def has_module_permission(self, request):
        return request.user.is_superuser

    def has_view_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_add_permission(self, request):
        return request.user.is_superuser

    def has_change_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_delete_permission(self, request, obj=None):
        return request.user.is_superuser


class AcademyQuizAnswerInline(admin.TabularInline):
    model = AcademyQuizAnswer
    extra = 0
    can_delete = False
    readonly_fields = (
        "question", "selected_option_key", "is_correct", "review_snapshot", "answered_at"
    )


@admin.register(AcademyQuizAttempt)
class AcademyQuizAttemptAdmin(admin.ModelAdmin):
    list_display = (
        "id", "user", "content", "correct_answers", "total_questions", "started_at"
    )
    list_filter = ("content", "started_at")
    search_fields = ("user__phone_number", "content__title")
    readonly_fields = (
        "user", "content", "total_questions", "correct_answers",
        "started_at", "completed_at",
    )
    inlines = (AcademyQuizAnswerInline,)

    def has_module_permission(self, request):
        return request.user.is_superuser

    def has_view_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    def has_delete_permission(self, request, obj=None):
        return request.user.is_superuser

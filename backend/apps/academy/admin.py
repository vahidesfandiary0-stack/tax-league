from django.contrib import admin

from .models import AcademyContent, AcademySource, Course, Lesson, Section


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


class AcademySourceInline(admin.TabularInline):\n    model = AcademySource\n    extra = 0\n\n\n@admin.register(AcademyContent)
class AcademyContentAdmin(admin.ModelAdmin):
    list_display = ("title", "category", "review_status", "confidence", "is_exclusive", "is_active", "sort_order", "updated_at")
    list_editable = ("is_exclusive", "is_active", "sort_order")
    list_filter = ("category", "review_status", "confidence", "is_exclusive", "is_active")
    search_fields = ("title", "summary", "body", "source_title")
    ordering = ("sort_order", "-updated_at")
    readonly_fields = ("created_at", "updated_at", "reviewed_at")\n    inlines = (AcademySourceInline,)
    fieldsets = (
        ("محتوا", {"fields": ("slug", "title", "summary", "category", "body", "trap_type", "learning_objectives")}),
        ("منبع و اعتبار", {"fields": ("source_title", "source_url", "legal_effective_date")}),
        ("بازبینی علمی و حقوقی", {"fields": ("review_status", "confidence", "reviewer", "reviewed_at", "review_notes")}),\n        ("دسترسی و انتشار", {"fields": ("is_exclusive", "is_active", "sort_order")}),
        ("سوابق", {"fields": ("created_at", "updated_at")}),
    )

    def save_model(self, request, obj, form, change):\n        if obj.review_status == AcademyContent.ReviewStatus.APPROVED and obj.reviewer_id is None:\n            obj.reviewer = request.user\n        super().save_model(request, obj, form, change)\n\n    def has_module_permission(self, request):
        return request.user.is_superuser

    def has_view_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_add_permission(self, request):
        return request.user.is_superuser

    def has_change_permission(self, request, obj=None):
        return request.user.is_superuser

    def has_delete_permission(self, request, obj=None):
        return request.user.is_superuser

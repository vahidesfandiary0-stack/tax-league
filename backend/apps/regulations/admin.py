from django.contrib import admin
from django.http import FileResponse, Http404
from django.urls import path, reverse
from django.utils import timezone
from django.utils.html import format_html

from .models import (
    RegulationSource,
    RegulationDocument,
    RegulationVersion,
    RegulationChange,
)


@admin.register(RegulationSource)
class RegulationSourceAdmin(admin.ModelAdmin):
    list_display = ("name", "base_url", "is_active", "check_interval_hours", "last_success_at")
    list_filter = ("is_active",)
    search_fields = ("name", "base_url")
    readonly_fields = ("last_checked_at", "last_success_at", "last_error", "created_at")


@admin.register(RegulationDocument)
class RegulationDocumentAdmin(admin.ModelAdmin):
    list_display = (
        "title", "document_type", "official_number",
        "issuing_authority", "legal_status", "publication_date",
    )
    list_filter = ("document_type", "legal_status", "issuing_authority")
    search_fields = ("title", "official_number", "issuing_authority")
    readonly_fields = ("first_seen_at", "last_seen_at", "created_at", "updated_at")
    date_hierarchy = "publication_date"


@admin.register(RegulationVersion)
class RegulationVersionAdmin(admin.ModelAdmin):
    list_display = (
        "document", "version_number", "extraction_method",
        "extraction_quality", "is_reviewed", "captured_at", "private_download",
    )
    list_filter = ("is_reviewed", "extraction_method")
    search_fields = ("document__title", "content", "content_sha256")
    readonly_fields = (
        "document", "version_number", "content", "content_sha256",
        "original_file", "extraction_method", "extraction_quality",
        "source_metadata", "captured_at", "is_reviewed",
        "reviewed_by", "reviewed_at",
    )

    def has_add_permission(self, request):
        return False

    def has_change_permission(self, request, obj=None):
        return False

    @admin.display(description="فایل اصلی")
    def private_download(self, obj):
        if not obj.original_file:
            return "فایل موجود نیست"
        url = reverse("admin:regulationversion_download_original", args=[obj.pk])
        return format_html('<a href="{}">دریافت امن PDF</a>', url)

    def get_urls(self):
        custom = [
            path(
                "<path:object_id>/download-original/",
                self.admin_site.admin_view(self.download_original),
                name="regulationversion_download_original",
            ),
        ]
        return custom + super().get_urls()

    def download_original(self, request, object_id):
        try:
            version = self.get_queryset(request).get(pk=object_id)
        except (RegulationVersion.DoesNotExist, ValueError):
            raise Http404
        if not self.has_view_permission(request, version) or not version.original_file:
            raise Http404
        try:
            file_handle = version.original_file.open("rb")
        except (FileNotFoundError, OSError):
            raise Http404
        return FileResponse(
            file_handle,
            as_attachment=True,
            filename=f"regulation-version-{version.pk}.pdf",
            content_type="application/pdf",
        )


@admin.register(RegulationChange)
class RegulationChangeAdmin(admin.ModelAdmin):
    list_display = (
        "document", "change_type", "review_status",
        "detected_at", "reviewed_by",
    )
    list_filter = ("change_type", "review_status")
    search_fields = ("document__title", "summary", "review_note")
    readonly_fields = ("detected_at", "reviewed_by", "reviewed_at")

    def save_model(self, request, obj, form, change):
        if change and obj.review_status in (
            RegulationChange.ReviewStatus.CONFIRMED,
            RegulationChange.ReviewStatus.REJECTED,
        ):
            obj.reviewed_by = request.user
            obj.reviewed_at = timezone.now()
        super().save_model(request, obj, form, change)

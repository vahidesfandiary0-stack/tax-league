import hashlib
from urllib.parse import urlparse

from django.core.management.base import BaseCommand
from django.db import transaction
from django.db.models import Max
from django.utils import timezone

from apps.regulations.models import (
    RegulationChange,
    RegulationDocument,
    RegulationSource,
    RegulationVersion,
)
from apps.regulations.services.archive_store import delete_private_file, store_private_pdf
from apps.regulations.services.extractor import extract_pdf_text
from apps.regulations.services.listing import extract_pdf_links
from apps.regulations.services.safe_fetch import fetch_url


MAX_PDFS_PER_SOURCE = 40
MAX_PDF_BYTES = 15 * 1024 * 1024
MAX_HTML_BYTES = 2 * 1024 * 1024


class Command(BaseCommand):
    help = "پایش منابع HTTPS مقررات، ثبت نسخه‌های تازه و نگهداری خصوصی فایل اصلی."

    def add_arguments(self, parser):
        parser.add_argument("--source-id", type=int)
        parser.add_argument("--force", action="store_true")
        parser.add_argument("--limit", type=int, default=MAX_PDFS_PER_SOURCE)

    def handle(self, *args, **options):
        limit = max(1, min(int(options["limit"]), MAX_PDFS_PER_SOURCE))
        sources = RegulationSource.objects.filter(is_active=True)
        if options["source_id"]:
            sources = sources.filter(pk=options["source_id"])
        if not sources.exists():
            self.stdout.write("منبع فعال برای پایش پیدا نشد.")
            return

        total_new = 0
        total_seen = 0
        failures = 0
        now = timezone.now()

        for source in sources:
            if not options["force"] and source.last_checked_at:
                due_at = source.last_checked_at + timezone.timedelta(
                    hours=max(1, source.check_interval_hours)
                )
                if due_at > now:
                    self.stdout.write(f"رد شد (هنوز موعد پایش نرسیده): {source.name}")
                    continue

            source.last_checked_at = timezone.now()
            source.last_error = ""
            source.save(update_fields=["last_checked_at", "last_error"])

            try:
                html, content_type = fetch_url(source.base_url, max_bytes=MAX_HTML_BYTES)
                if "html" not in content_type and not html.lstrip().startswith((b"<!DOCTYPE", b"<html", b"<")):
                    raise ValueError("نشانی منبع صفحه HTML فهرست مقررات برنگرداند.")
                links = extract_pdf_links(html, source.base_url, max_links=limit)
                source_new = 0

                for item in links:
                    url = item["url"]
                    external_id = hashlib.sha256(url.encode("utf-8")).hexdigest()
                    title = item["title"] or urlparse(url).path.rsplit("/", 1)[-1] or "سند بدون عنوان"
                    stored_name = None
                    stored_created = False
                    try:
                        pdf_bytes, pdf_type = fetch_url(url, max_bytes=MAX_PDF_BYTES)
                        if not pdf_bytes.startswith(b"%PDF-"):
                            raise ValueError("فایل پیوندشده PDF معتبر نیست.")
                        digest = hashlib.sha256(pdf_bytes).hexdigest()

                        with transaction.atomic():
                            document, created = RegulationDocument.objects.get_or_create(
                                source=source,
                                external_id=external_id,
                                defaults={
                                    "title": title[:1000],
                                    "document_type": RegulationDocument.DocumentType.OTHER,
                                    "original_url": url,
                                },
                            )
                            document = RegulationDocument.objects.select_for_update().get(pk=document.pk)
                            document.last_seen_at = timezone.now()
                            if not document.title and title:
                                document.title = title[:1000]
                            document.save(update_fields=["last_seen_at", "title", "updated_at"])

                            if document.versions.filter(content_sha256=digest).exists():
                                total_seen += 1
                                continue

                            previous = document.versions.order_by("-version_number").first()
                            version_number = (previous.version_number if previous else 0) + 1
                            stored_name, stored_created = store_private_pdf(pdf_bytes, digest)
                            extracted = extract_pdf_text(pdf_bytes)
                            version = RegulationVersion.objects.create(
                                document=document,
                                version_number=version_number,
                                content=extracted["content"],
                                content_sha256=digest,
                                original_file=stored_name,
                                extraction_method=extracted["method"],
                                extraction_quality=extracted["quality"],
                                source_metadata={
                                    **extracted["metadata"],
                                    "content_type": pdf_type,
                                    "source_url": url,
                                },
                            )
                            document.latest_version = version_number
                            document.save(update_fields=["latest_version", "updated_at"])
                            RegulationChange.objects.create(
                                document=document,
                                old_version=previous,
                                new_version=version,
                                change_type=(
                                    RegulationChange.ChangeType.CONTENT
                                    if previous else RegulationChange.ChangeType.NEW
                                ),
                                summary=(
                                    "نسخه جدید فایل منبع دریافت شد؛ وضعیت حقوقی نیازمند بررسی انسانی است."
                                    if previous else
                                    "سند جدید از منبع ثبت شد؛ نوع و وضعیت حقوقی نیازمند بررسی انسانی است."
                                ),
                            )
                            total_new += 1
                            source_new += 1
                    except Exception as exc:
                        if stored_name and stored_created:
                            delete_private_file(stored_name)
                        failures += 1
                        self.stderr.write(f"خطا در دریافت سند {url}: {exc}")

                source.last_success_at = timezone.now()
                source.last_error = ""
                source.save(update_fields=["last_success_at", "last_error"])
                self.stdout.write(
                    f"{source.name}: {len(links)} پیوند بررسی شد؛ {source_new} نسخه تازه ثبت شد."
                )
            except Exception as exc:
                failures += 1
                source.last_error = str(exc)[:4000]
                source.save(update_fields=["last_error"])
                self.stderr.write(f"خطا در منبع {source.name}: {exc}")

        self.stdout.write(self.style.SUCCESS(
            f"پایان پایش: {total_new} نسخه جدید، {total_seen} نسخه تکراری، {failures} خطا."
        ))

import json

from django.core.management.base import BaseCommand, CommandError

from apps.regulations.models import RegulationSource
from apps.regulations.services.listing import extract_pdf_links
from apps.regulations.services.safe_fetch import fetch_url


MAX_HTML_BYTES = 2 * 1024 * 1024
MAX_LINKS = 40


class Command(BaseCommand):
    help = "اسکن فقط‌خواندنی فهرست منابع مقررات و نمایش پیوندهای PDF؛ بدون ثبت یا دانلود اسناد."

    def add_arguments(self, parser):
        parser.add_argument("--source-id", type=int)
        parser.add_argument("--limit", type=int, default=MAX_LINKS)
        parser.add_argument("--json", action="store_true", dest="as_json")

    def handle(self, *args, **options):
        limit = max(1, min(int(options["limit"]), MAX_LINKS))
        sources = RegulationSource.objects.filter(is_active=True).order_by("name")
        if options["source_id"] is not None:
            sources = sources.filter(pk=options["source_id"])
            if not sources.exists():
                raise CommandError("منبع فعال با این شناسه پیدا نشد.")

        report = []
        for source in sources:
            try:
                body, content_type = fetch_url(
                    source.base_url,
                    max_bytes=MAX_HTML_BYTES,
                )
                if "html" not in content_type and not body.lstrip().startswith(
                    (b"<!DOCTYPE", b"<html", b"<")
                ):
                    raise ValueError("نشانی منبع صفحه HTML فهرست مقررات برنگرداند.")
                links = extract_pdf_links(
                    body,
                    source.base_url,
                    max_links=limit,
                )
                report.append({
                    "source_id": source.pk,
                    "source": source.name,
                    "base_url": source.base_url,
                    "count": len(links),
                    "links": links,
                    "error": None,
                })
            except Exception as exc:
                report.append({
                    "source_id": source.pk,
                    "source": source.name,
                    "base_url": source.base_url,
                    "count": 0,
                    "links": [],
                    "error": str(exc)[:1000],
                })

        if options["as_json"]:
            self.stdout.write(json.dumps(report, ensure_ascii=False, indent=2))
        else:
            if not report:
                self.stdout.write("هیچ منبع فعالی برای اسکن وجود ندارد.")
                return
            for item in report:
                self.stdout.write(f"{item['source']}: {item['count']} پیوند PDF")
                if item["error"]:
                    self.stderr.write(f"  خطا: {item['error']}")
                for link in item["links"]:
                    self.stdout.write(f"  - {link['title'] or 'بدون عنوان'}: {link['url']}")

        failed = sum(1 for item in report if item["error"])
        self.stdout.write(
            self.style.WARNING(f"اسکن با {failed} خطا پایان یافت.")
            if failed else self.style.SUCCESS("اسکن منابع با موفقیت پایان یافت.")
        )

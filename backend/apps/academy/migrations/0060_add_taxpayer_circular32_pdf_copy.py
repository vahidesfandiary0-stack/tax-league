from django.db import migrations


CONTENT_SLUG = "taxpayer-system-electronic-invoices-and-deductible-costs"


def add_pdf_copy_as_secondary_source(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    Source.objects.get_or_create(
        content=content,
        title="نسخه PDF سه‌صفحه‌ای بخشنامه ۲۰۰/۱۴۰۵/۳۲؛ پیوست بازنشر ثانویه",
        defaults={
            "source_type": "circular",
            "citation": (
                "بخشنامه شماره ۲۰۰/۱۴۰۵/۳۲ مورخ ۱۴۰۵/۰۴/۲۳؛ "
                "نسخه PDF سه‌صفحه‌ای پیوست‌شده به رکورد شناسه txs5000149556"
            ),
            "url": "https://api.gzita.com/api/v1/legal/attachments/tax-27/download",
            "published_on": None,
            "effective_from": None,
            "effective_until": None,
            "is_primary": False,
            "position": 5,
            "notes": (
                "نسخه PDF سه‌صفحه‌ای دریافت و با متن ساختاریافته تطبیق داده شد. "
                "فایل از میزبان مرکز قوانین گزیتا دریافت شده و خودِ میزبان، مرجع رسمی صادرکننده نیست؛ "
                "بنابراین منبع اولیه محسوب نمی‌شود. پیوند سامانه مقررات سازمان امور مالیاتی در منبع اصلی درس جداگانه حفظ شده است، "
                "اما دسترسی مستقیم به آن در زمان ممیزی ممکن نشد. تاریخ صدور مندرج در سربرگ PDF برابر ۱۴۰۵/۰۴/۲۳ است؛ "
                "تاریخ درج‌شده در بخش گردش/توزیع اداری انتهای فایل، تاریخ اجرای بخشنامه تلقی نشده است."
            ),
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0059_link_cgt_law_full_pdf_copy"),
    ]

    operations = [
        migrations.RunPython(add_pdf_copy_as_secondary_source, migrations.RunPython.noop),
    ]

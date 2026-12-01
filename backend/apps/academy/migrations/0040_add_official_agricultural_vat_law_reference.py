from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"
OFFICIAL_PORTAL_URL = (
    "https://media.dotic.ir/uploads/org/2021/07/06/162554707135235600.pdf"
)


def add_official_portal_reference(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    Source.objects.get_or_create(
        content=content,
        url=OFFICIAL_PORTAL_URL,
        defaults={
            "source_type": "law",
            "title": "نسخه ابلاغی قانون مالیات بر ارزش افزوده در پایگاه ملی اطلاع‌رسانی قوانین و مقررات",
            "citation": "قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰/۰۳/۰۲؛ ماده ۹ و تبصره جزء (۱) بند (الف)",
            "published_on": None,
            "effective_from": None,
            "is_primary": False,
            "position": 0,
            "notes": (
                "پیوند منتسب به پایگاه ملی اطلاع‌رسانی قوانین و مقررات (DOTIC) است. "
                "تا زمان بررسی مستقیم فایل و تطبیق نسخه ابلاغی، منبع اولیه محسوب نشود؛ "
                "تاریخ تصویب، ابلاغ و لازم‌الاجرا شدن باید جداگانه کنترل شوند."
            ),
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0039_mark_republished_agricultural_law_as_secondary"),
    ]

    operations = [
        migrations.RunPython(
            add_official_portal_reference,
            migrations.RunPython.noop,
        ),
    ]

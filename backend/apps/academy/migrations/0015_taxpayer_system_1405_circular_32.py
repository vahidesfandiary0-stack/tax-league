from datetime import date

from django.db import migrations


CONTENT_SLUG = "taxpayer-system-electronic-invoices-and-deductible-costs"

UPDATE_TEXT = """

### ۶. تغییرات اجرایی بعدی؛ بخشنامه ۲۰۰/۱۴۰۵/۳۲ را به همه تخلفات تعمیم ندهید

بخشنامه شماره ۲۰۰/۱۴۰۵/۳۲ مورخ ۱۴۰۵/۰۴/۲۳، نحوه رسیدگی به برخی تخلفات موضوع بندهای «ب» و «پ» ماده ۲۲، از جمله عدم استفاده از پایانه فروشگاهی یا حافظه مالیاتی و برخی وضعیت‌های واریز وجوه به حساب‌های اعلام‌نشده را اصلاح کرده است. در این بخشنامه برای حالتی که مؤدی در تمام مدت الزام، هیچ استفاده‌ای از پایانه/حافظه نکرده، و حالتی که بخشی از فروش از مسیرهای مقرر ثبت یا انجام شده، تفکیک شده است.

**مرز مهم:** این بخشنامه را نباید به بند «الف» ماده ۲۲ (عدم صدور صورتحساب الکترونیکی) تعمیم داد؛ موضوع و قلمرو آن بندهای «ب» و «پ» است. همچنین بخشنامه اجرایی نمی‌تواند جایگزین متن قانون و اصلاحیه ۱۴۰۴/۰۴/۰۸ شود. در هر پرونده، نوع دقیق تخلف، دوره مالی و تاریخ لازم‌الاجرا شدن مقرره را مشخص کنید.

**کنترل منبع:** شناسه سند در سامانه مقررات سازمان امور مالیاتی txs5000149556 است؛ نسخه ابلاغی و همه بندهای اصلاح‌شده باید پیش از تأیید نهایی مستقیماً از مرجع رسمی تطبیق داده شود.
"""


def update_taxpayer_content(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if not content:
        return

    if "بخشنامه ۲۰۰/۱۴۰۵/۳۲ را به همه تخلفات تعمیم ندهید" not in content.body:
        content.body = content.body.rstrip() + UPDATE_TEXT
        content.save(update_fields=["body"])

    objectives = list(content.learning_objectives or [])
    objective = "تفکیک قلمرو بخشنامه ۲۰۰/۱۴۰۵/۳۲ از بند الف ماده ۲۲"
    if objective not in objectives:
        objectives.append(objective)
        content.learning_objectives = objectives
        content.save(update_fields=["learning_objectives"])

    Source.objects.get_or_create(
        content=content,
        title="بخشنامه شماره ۲۰۰/۱۴۰۵/۳۲ سازمان امور مالیاتی",
        defaults={
            "source_type": "circular",
            "citation": "مورخ ۱۴۰۵/۰۴/۲۳؛ اصلاح نحوه رسیدگی به برخی جرائم بندهای ب و پ ماده ۲۲ قانون پایانه‌های فروشگاهی و سامانه مؤدیان",
            "url": "https://regulation.tax.gov.ir/lwvi?lid=txs5000149556&ty=mq&txt=",
            "published_on": date(2026, 7, 14),
            "effective_from": date(2026, 7, 14),
            "is_primary": False,
            "position": 4,
            "notes": "شناسه سند سامانه مقررات؛ متن ابلاغی باید پیش از تأیید نهایی مستقیماً از مرجع رسمی کنترل شود. دامنه این بخشنامه بندهای ب و پ ماده ۲۲ است و نباید به بند الف تعمیم داده شود.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0014_seed_corporate_tax_trapology"),
    ]

    operations = [
        migrations.RunPython(update_taxpayer_content, migrations.RunPython.noop),
    ]

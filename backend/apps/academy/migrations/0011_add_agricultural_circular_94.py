from datetime import date

from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"

UPDATE_TEXT = """

### ۶. بخشنامه ۲۰۰/۱۴۰۴/۹۴؛ ابلاغ آرای دیوان و معیار تکمیلی تشخیص فرآوری

در تاریخ ۱۴۰۴/۰۸/۲۷، سازمان امور مالیاتی بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ را برای ابلاغ و اجرای آرای هیأت عمومی صادر کرد. این بخشنامه جایگزین بخشنامه‌های ۲۰۰/۱۴۰۴/۶۹ و ۲۰۰/۱۴۰۴/۹۲ اعلام شده است. در متن منتشرشده، برای تشخیص فرآوری به تعاریف استانداردهای ملی مرتبط نیز ارجاع شده و تصریح شده است که موارد مذکور در تبصره جزء (۱) بند (الف) ماده ۹ باید به‌عنوان استثناهای غیرحصری در نظر گرفته شوند.

در بازنشر متن بخشنامه ۹۴، پودر کردن، خرد کردن و طعم‌دار کردن با افزودنی نیز از مصادیق فرآوری محصولات کشاورزی محسوب نشده‌اند. بنابراین در پرونده‌های مربوط به این عملیات، علاوه بر متن ماده ۹ و آرای هیأت عمومی، باید بخشنامه ۹۴ و ماهیت واقعی عملیات بررسی شود؛ از این حکم نباید معافیت عام برای هر نوع تغییر صنعتی یا شیمیایی محصول استنباط کرد.

**کنترل اعتبار:** شناسه و تاریخ بخشنامه ۹۴ در سامانه ساختاریافته مقررات به شناسه سند txs5000116983 ارجاع داده شده است. پیوند سامانه رسمی در رکورد منبع درج شده، اما دریافت مستقیم متن رسمی در زمان تدوین ممکن نشد؛ بنابراین این درس همچنان پیش‌نویس است و متن کامل بخشنامه، پیوست‌ها و دامنه دقیق استثناها باید پیش از تأیید نهایی با نسخه رسمی تطبیق شود.
"""


def update_agricultural_content(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if not content:
        return

    if "بخشنامه ۲۰۰/۱۴۰۴/۹۴؛ ابلاغ آرای دیوان" not in content.body:
        content.body = content.body.rstrip() + UPDATE_TEXT
        content.save(update_fields=["body"])

    objectives = list(content.learning_objectives or [])
    objective = "اعمال بخشنامه ۲۰۰/۱۴۰۴/۹۴ و کنترل جایگزینی بخشنامه‌های ۶۹ و ۹۲"
    if objective not in objectives:
        objectives.append(objective)
        content.learning_objectives = objectives
        content.save(update_fields=["learning_objectives"])

    Source.objects.get_or_create(
        content=content,
        title="بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ سازمان امور مالیاتی",
        defaults={
            "source_type": "circular",
            "citation": "مورخ ۱۴۰۴/۰۸/۲۷؛ ابلاغ آرای ۶۲۱۸ و ۶۴۲۵ هیأت عمومی و جایگزینی بخشنامه‌های ۶۹ و ۹۲",
            "url": "https://regulation.tax.gov.ir/lwvi?lid=txs5000116983&ty=mq&txt=",
            "published_on": date(2025, 11, 18),
            "effective_from": date(2025, 11, 18),
            "is_primary": False,
            "position": 5,
            "notes": "پیوند به رکورد سامانه رسمی مقررات از طریق شناسه txs5000116983؛ متن رسمی و پیوست‌ها در زمان تدوین مستقیماً دریافت نشدند. پیش از تأیید انتشار باید با نسخه رسمی تطبیق شود.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0010_question_trap_type"),
    ]

    operations = [
        migrations.RunPython(update_agricultural_content, migrations.RunPython.noop),
    ]

from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"
SOURCE_TITLE = "بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ سازمان امور مالیاتی"


def correct_agricultural_circular_94_scope(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    body = body.replace(
        "این بخشنامه جایگزین بخشنامه‌های ۲۰۰/۱۴۰۴/۶۹ و ۲۰۰/۱۴۰۴/۹۲ اعلام شده است. "
        "در متن منتشرشده، برای تشخیص فرآوری به تعاریف استانداردهای ملی مرتبط نیز ارجاع شده و تصریح شده است که موارد مذکور در تبصره جزء (۱) بند (الف) ماده ۹ باید به‌عنوان استثناهای غیرحصری در نظر گرفته شوند.",
        "موضوع بخشنامه ۲۰۰/۱۴۰۴/۹۴، ابلاغ آرای شماره ۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ و ۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ هیأت عمومی دیوان عدالت اداری است. "
        "در بازنشر متن این بخشنامه، پودر کردن، خرد کردن و طعم‌دار کردن با افزودنی از مصادیق فرآوری محصولات کشاورزی محسوب نشده‌اند. "
        "این گزاره را باید به موضوع و مفاد دو رأی ابلاغ‌شده محدود کرد و نباید عبارت‌ها یا استدلال‌های بخشنامه ۲۰۰/۱۴۰۴/۹۲ را به بخشنامه ۹۴ نسبت داد."
    )
    correction = (
        "\\n\\n### تفکیک بخشنامه ۹۴ از بخشنامه ابطال‌شده ۹۲ و حدود استناد\\n\\n"
        "دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۲۲۰۶۰۶۱ مورخ ۱۴۰۴/۰۸/۲۷، بخشنامه ۲۰۰/۱۴۰۴/۹۲ مورخ ۱۴۰۴/۰۸/۲۵ را به علت مغایرت با آرای پیشین هیأت عمومی، از تاریخ صدور ابطال کرده است. "
        "بنابراین نباید استدلال بخشنامه ۹۲ درباره تعریف محصول خام با اتکا به آیین‌نامه برنامه هفتم یا معیار «هر عملیات غیرکشاورزی» را به‌عنوان حکم معتبر یا مفاد بخشنامه ۹۴ آموزش داد. "
        "بخشنامه ۹۴ در منابع بازنشرشده به‌عنوان ابلاغ آرای ۶۲۱۸ و ۶۴۲۵ معرفی شده است؛ متن امضاشده و پیوست‌های آن هنوز باید از سامانه رسمی سازمان دریافت و تطبیق شوند. "
        "تا آن زمان، مبنای اصلی آموزشی باید خود دو دادنامه و ماده ۹ باشد، نه خلاصه ثانویه بخشنامه."
    )
    marker = "### تفکیک بخشنامه ۹۴ از بخشنامه ابطال‌شده ۹۲ و حدود استناد"
    if marker not in body:
        body = body.rstrip() + correction

    content.body = body
    content.confidence = "medium"
    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "body", "confidence", "review_status", "is_active",
        "reviewer", "reviewed_at", "updated_at",
    ])

    Source.objects.filter(
        content__slug=CONTENT_SLUG,
        title=SOURCE_TITLE,
    ).update(
        effective_from=None,
        is_primary=False,
        notes=(
            "شناسه رکورد سامانه مقررات: txs5000116983. موضوع اعلام‌شده: ابلاغ آرای ۶۲۱۸ و ۶۴۲۵. "
            "تاریخ ابلاغ ۱۴۰۴/۰۸/۲۷ از بازنشرها ثبت شده؛ متن امضاشده و پیوست‌ها مستقیماً دریافت و راستی‌آزمایی نشده‌اند. "
            "این بخشنامه را با بخشنامه ۲۰۰/۱۴۰۴/۹۲ که در همان تاریخ به موجب دادنامه ۱۴۰۴۳۱۳۹۰۰۰۲۲۰۶۰۶۱ ابطال شد، خلط نکنید."
        ),
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0046_clarify_capital_gain_invoice_dates"),
    ]

    operations = [
        migrations.RunPython(
            correct_agricultural_circular_94_scope,
            migrations.RunPython.noop,
        ),
    ]

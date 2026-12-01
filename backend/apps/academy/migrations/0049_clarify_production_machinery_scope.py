from django.db import migrations


CONTENT_SLUG = "vat-input-credit-exempt-mixed-activities"
SOURCE_TITLE = "دستورالعمل شماره ۲۰۰/۱۴۰۲/۵۱۲ درباره اعتبار مالیات خرید ماشین‌آلات خطوط تولید"


def clarify_machinery_vs_equipment(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    marker = "### ۷. مرز ماشین‌آلات خط تولید با تجهیزات"
    addition = (
        "\n\n" + marker + "\n\n"
        "در بند ۴ دستورالعمل شماره ۲۰۰/۱۴۰۲/۵۱۲ تصریح شده است که مالیات خرید ماشین‌آلات خطوط تولید، "
        "صرف‌نظر از اینکه در تولید کالای مشمول، خدمت مشمول یا فعالیت مختلط به‌کار رود، قابل کسر، تهاتر و استرداد است. "
        "تبصره همان بند، حکم ویژه تبصره ۴ ماده ۸ را قابل تسری به «تجهیزات» نمی‌داند و مقرر می‌کند مالیات خرید تجهیزات "
        "با رعایت تبصره‌های ۲ و ۳ ماده ۸ بررسی شود.\n\n"
        "نتیجه آموزشی: نام‌گذاری فاکتور یا استفاده از دارایی در کارخانه به‌تنهایی کافی نیست. باید ماهیت فنی دارایی، "
        "نقش مستقیم آن در خط تولید و تفکیک آن از تجهیزات/لوازم جانبی مستند شود. اگر دارایی واقعاً «تجهیزات» باشد، "
        "از امتیاز مستقل تبصره ۴ استفاده نمی‌کند؛ اما این به معنای رد خودکار اعتبار آن نیست و باید امکان اعتبار طبق قواعد "
        "عمومی تبصره‌های ۲ و ۳، با توجه به نوع فعالیت و مصرف، بررسی شود.\n\n"
        "این دستورالعمل را نیز باید در کنار دادنامه‌های ابطال‌شده خواند: رأی ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ نامه‌ای را ابطال کرد "
        "که اطلاق حق استرداد تبصره ۴ را با ارجاع به دستورالعمل سابق نادیده می‌گرفت؛ رأی ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰ "
        "بند ۲ و تبصره بند ۶ دستورالعمل ۵۱۲ را در موضوع آزادسازی تضمین واردات ابطال کرد، نه بند ۴ را. "
        "پس نه می‌توان استثنای ماشین‌آلات را به همه تجهیزات گسترش داد و نه می‌توان حق تبصره ۴ را با شرط تسویه بدهی‌های نامرتبط محدود کرد.\n\n"
        "**محدودیت منبع:** نسخه PDF دستورالعمل در مخزن بازنشر مقررات گمرکی در دسترس است، نه از نشانی رسمی سازمان مالیاتی؛ "
        "تا دریافت نسخه مستقیم رسمی، منبع ثانویه باقی می‌ماند و درس در وضعیت بازبینی می‌ماند."
    )
    body = content.body or ""
    if marker not in body:
        content.body = body.rstrip() + addition
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.confidence = "medium"
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "confidence", "updated_at",
        ])

    Source.objects.get_or_create(
        content=content,
        title=SOURCE_TITLE,
        defaults={
            "source_type": "circular",
            "citation": "بند ۴ و تبصره آن؛ دستورالعمل شماره ۲۰۰/۱۴۰۲/۵۱۲ مورخ ۱۴۰۲/۱۲/۰۹",
            "url": "https://www.atarkhis.com/wp-content/uploads/2024/03/169.1402.1831674-14021220.pdf",
            "is_primary": False,
            "position": 7,
            "notes": "PDF بازنشرشده دستورالعمل؛ بند ۴ ماشین‌آلات خطوط تولید را مشمول حکم ویژه می‌داند و تبصره بند، تجهیزات را از تسری آن خارج و تابع تبصره‌های ۲ و ۳ ماده ۸ می‌کند. نسخه رسمی از پایگاه سازمان امور مالیاتی هنوز دریافت نشده است.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0048_add_vat_guarantee_release_ruling"),
    ]

    operations = [
        migrations.RunPython(
            clarify_machinery_vs_equipment,
            migrations.RunPython.noop,
        ),
    ]

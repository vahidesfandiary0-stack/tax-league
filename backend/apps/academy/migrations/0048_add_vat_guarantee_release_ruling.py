from datetime import date

from django.db import migrations


CONTENT_SLUG = "vat-input-credit-exempt-mixed-activities"
SOURCE_TITLE = "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰ هیأت عمومی دیوان عدالت اداری"


def add_guarantee_release_ruling_context(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    marker = "### ۶. تفکیک اعتبار مالیاتی از آزادسازی تضمین واردات"
    addition = (
        "\n\n" + marker + "\n\n"
        "دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰ هیأت عمومی دیوان عدالت اداری مورخ ۱۴۰۴/۱۱/۲۱، "
        "بند ۲ و تبصره بند ۶ دستورالعمل ۲۰۰/۱۴۰۲/۵۱۲ را از تاریخ صدور ابطال کرده است. "
        "موضوع مستقیم این رأی، شرایط آزادسازی تضمین‌های اخذشده برای ترخیص ماشین‌آلات و تجهیزات خطوط تولید است؛ "
        "دیوان شرط‌گذاری عامِ تسویه همه بدهی‌های مالیات بر ارزش افزوده برای آزادسازی آن تضمین‌ها را خلاف قانون دانسته است.\n\n"
        "این رأی را نباید بیش از موضوع آن توسعه داد: ابطال بند ۲ و تبصره بند ۶، به‌خودی‌خود به معنای ابطال بند ۴ همان دستورالعمل "
        "یا صدور حکم عام درباره اعتبار مالیاتی هر نوع «تجهیزات» نیست. در تحلیل اعتبار خرید، متن تبصره ۴ ماده ۸، "
        "نوع واقعی دارایی و اینکه واقعاً ماشین‌آلات خط تولید است یا تجهیزات/لوازم جانبی، باید جداگانه احراز شود. "
        "همچنین رأی مربوط به آزادسازی تضمین واردات را با رأی ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ مورخ ۱۴۰۱/۰۸/۱۷ درباره نامه ۲۰۰۳۲/۲۱۰/ص خلط نکنید؛ "
        "هر دو رأی از حق قانونی مؤدی حمایت می‌کنند، اما موضوع مقرره ابطال‌شده در آنها یکسان نیست.\n\n"
        "**کنترل منبع:** متن دادنامه در زمان تدوین از بازنشر حقوقی دریافت شده و هنوز نسخه امضاشده/ابلاغی آن از پایگاه رسمی دیوان یا روزنامه رسمی در این رکورد تأیید نشده است؛ "
        "بنابراین منبع به‌عنوان غیر اولیه ثبت می‌شود و این درس همچنان پیش‌نویس بازبینی است."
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
            "source_type": "ruling",
            "citation": "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰، مورخ ۱۴۰۴/۱۱/۲۱؛ ابطال بند ۲ و تبصره بند ۶ دستورالعمل ۲۰۰/۱۴۰۲/۵۱۲",
            "url": "https://hoghogh.ai/case-law/ابطال-بند-۲-و-تبصره-بند-۶-دستورالعمل-شماره-۲۰۰-۱۴۰۲-۵۱۲-مورخ-۱۴۰۲-۱۲-۹-رییس-کل-سازمان-امور-مالیاتی-کشور-140431390003003630",
            "published_on": date(2026, 2, 10),
            "effective_from": None,
            "is_primary": False,
            "position": 6,
            "notes": "بازنشر متن رأی؛ نسخه رسمی امضاشده/ابلاغی هنوز مستقلاً از پایگاه رسمی دیوان یا روزنامه رسمی دریافت نشده است. موضوع رأی آزادسازی تضمین‌های واردات و ابطال بند ۲ و تبصره بند ۶ دستورالعمل است؛ آن را به ابطال بند ۴ یا حکم عام اعتبار همه تجهیزات تعمیم ندهید.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0047_correct_agricultural_circular_94_scope"),
    ]

    operations = [
        migrations.RunPython(
            add_guarantee_release_ruling_context,
            migrations.RunPython.noop,
        ),
    ]

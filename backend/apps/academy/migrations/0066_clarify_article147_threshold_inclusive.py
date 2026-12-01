from django.db import migrations


CONTENT_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"


def clarify_inclusive_article_147_threshold(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    original = body

    replacements = (
        (
            "هزینه پرداختیِ غیرتهاتری که از حدنصاب مقرر بیشتر است",
            "هزینه پرداختیِ غیرتهاتری که مبلغ آن به حدنصاب مقرر یا بیشتر می‌رسد",
        ),
        (
            "هزینه پرداختی غیرتهاتری که از حدنصاب مقرر بیشتر است",
            "هزینه پرداختی غیرتهاتری که مبلغ آن به حدنصاب مقرر یا بیشتر می‌رسد",
        ),
        (
            "هزینه‌ای که از حدنصاب مقرر بیشتر باشد",
            "هزینه‌ای که مبلغ آن به حدنصاب مقرر یا بیشتر برسد",
        ),
        (
            "بیشتر از حدنصاب مقرر باشد",
            "به میزان حدنصاب مقرر یا بیشتر باشد",
        ),
    )
    for old, new in replacements:
        body = body.replace(old, new)

    marker = "### ۱-۲. شمول مبلغ مساوی حدنصاب تبصره ۳ ماده ۱۴۷"
    clarification = (
        "\n\n" + marker + "\n\n"
        "در حکم تبصره ۳ ماده ۱۴۷، عبارت حدنصاب «از مبلغ چهارصد میلیون (۴۰۰٬۰۰۰٬۰۰۰) ریال به بالا» است؛ "
        "بنابراین پرداخت غیرتهاتری دقیقاً به مبلغ ۴۰۰ میلیون ریال نیز مشمول الزام پرداخت یا تسویه از طریق سامانه بانکی است. "
        "عبارت «بیشتر از ۴۰۰ میلیون ریال» دامنه حکم را به‌اشتباه محدود می‌کند. "
        "این نصاب برای صاحبان مشاغل و اشخاص حقوقی که سال مالی آنها از ۱۴۰۵/۰۱/۰۱ آغاز می‌شود، "
        "طبق متن بازنشرشده تصویب‌نامه قابل اعمال اعلام شده است؛ تا دریافت نسخه رسمی ابلاغی، منبع همچنان ثانویه و درس در وضعیت بازبینی می‌ماند."
    )
    if marker not in body:
        body = body.rstrip() + clarification

    if body != original:
        content.body = body
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.confidence = "medium"
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "confidence", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0065_correct_inheritance_unlicensed_deposit_rate"),
    ]

    operations = [
        migrations.RunPython(
            clarify_inclusive_article_147_threshold,
            migrations.RunPython.noop,
        ),
    ]

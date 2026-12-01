from django.db import migrations


CONTENT_SLUG = "deductible-expenses-and-depreciation-revaluation-sale-loss"


def add_sale_loss_calculation_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question, created = Question.objects.get_or_create(
        content=content,
        position=4,
        defaults={
            "prompt": (
                "شرکت «الف» ماشینی را به بهای تاریخی ۱۰ میلیارد ریال خریداری کرده است. "
                "تا تاریخ فروش، استهلاک قابل قبول مالیاتی آن طبق مقررات ۶ میلیارد ریال است. "
                "شرکت در دفاتر مالی، ماشین را ۳ میلیارد ریال تجدید ارزیابی کرده و ارزش دفتری فعلی را "
                "با احتساب این افزایش ثبت کرده است. ماشین به بهای ۳٫۲ میلیارد ریال فروخته می‌شود. "
                "با فرض تحقق سایر شرایط تبصره ۲ ماده ۱۴۹، زیان قابل قبول مالیاتی فروش چقدر است؟"
            ),
            "options": [
                {"key": "A", "text": "۳٫۸ میلیارد ریال؛ زیرا ارزش دفتری پس از تجدید ارزیابی، یعنی ۷ میلیارد ریال، مبنای کسر بهای فروش است."},
                {"key": "B", "text": "۰٫۸ میلیارد ریال؛ زیرا ارزش مستهلک‌نشده بدون اعمال تجدید ارزیابی، یعنی ۴ میلیارد ریال، با بهای فروش مقایسه می‌شود."},
                {"key": "C", "text": "۶٫۸ میلیارد ریال؛ زیرا بهای تاریخی ۱۰ میلیارد ریال پس از کسر بهای فروش، تماماً زیان قابل قبول است."},
                {"key": "D", "text": "۳ میلیارد ریال؛ زیرا افزایش ناشی از تجدید ارزیابی باید از ارزش دفتری کسر شود و سپس بهای فروش نادیده گرفته شود."},
            ],
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ تبصره ۲ برای دارایی تجدید ارزیابی‌شده، ارزش دفتری بدون اعمال تجدید ارزیابی را مبنا قرار می‌دهد؛ افزایش ۳ میلیارد ریالی وارد محاسبه نمی‌شود.",
                "B": "درست است؛ ارزش مستهلک‌نشده مالیاتی برابر ۱۰ منهای ۶، یعنی ۴ میلیارد ریال است. با کسر بهای فروش ۳٫۲ میلیارد ریالی، زیان قابل بررسی ۰٫۸ میلیارد ریال خواهد بود.",
                "C": "نادرست است؛ بهای تاریخی ناخالص مبنا نیست؛ استهلاک قابل قبول مالیاتی باید از آن کسر شود تا ارزش مستهلک‌نشده به دست آید.",
                "D": "نادرست است؛ پس از حذف اثر تجدید ارزیابی، حاصل فروش همچنان باید از ارزش مستهلک‌نشده کسر شود؛ مبلغ افزایش تجدید ارزیابی به‌تنهایی زیان نیست.",
            },
            "explanation": (
                "ابتدا اثر تجدید ارزیابی را از مبنا کنار بگذارید؛ سپس ارزش مستهلک‌نشده را از بهای تاریخی پس از کسر استهلاک قابل قبول مالیاتی به دست آورید. "
                "در پایان، بهای فروش را از آن کم کنید: ۱۰ − ۶ − ۳٫۲ = ۰٫۸ میلیارد ریال."
            ),
            "trap_type": "tax_undepreciated_value_after_revaluation",
            "difficulty": "advanced",
            "is_active": False,
        },
    )

    if created:
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.save(update_fields=[
            "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0021_clear_agricultural_effective_dates"),
    ]

    operations = [
        migrations.RunPython(
            add_sale_loss_calculation_question,
            migrations.RunPython.noop,
        ),
    ]

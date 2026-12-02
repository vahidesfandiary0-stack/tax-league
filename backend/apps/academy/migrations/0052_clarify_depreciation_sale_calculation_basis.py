from django.db import migrations


CONTENT_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"


def make_pre_revaluation_book_value_explicit(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return
    question = Question.objects.filter(content=content, position=4).first()
    if question is None:
        return

    question.prompt = (
        "شرکت «الف» ماشینی را به بهای تاریخی ۱۰ میلیارد ریال خریداری کرده است. "
        "تا تاریخ تجدید ارزیابی، استهلاک انباشته ثبت‌شده در دفاتر ۶ میلیارد ریال است و فرض سؤال این است "
        "که تمام این مبلغ طبق جداول و مقررات مالیاتی نیز قابل قبول بوده است؛ بنابراین ارزش دفتری دارایی "
        "بدون اعمال تجدید ارزیابی ۴ میلیارد ریال است. شرکت بعداً ماشین را ۳ میلیارد ریال تجدید ارزیابی کرده "
        "و ارزش دفتری فعلی را با احتساب این افزایش ثبت کرده است. ماشین به بهای ۳٫۲ میلیارد ریال فروخته می‌شود. "
        "با فرض تحقق سایر شرایط تبصره ۲ ماده ۱۴۹، زیان قابل قبول مالیاتی فروش چقدر است؟"
    )
    question.explanation = (
        "مبنای قانونی برای دارایی تجدید ارزیابی‌شده، ارزش دفتری بدون اعمال تجدید ارزیابی است. "
        "ارزش دفتری پیش از تجدید ارزیابی ۱۰ منهای ۶، یعنی ۴ میلیارد ریال است. "
        "افزایش ۳ میلیارد ریالی تجدید ارزیابی وارد محاسبه نمی‌شود؛ پس زیان فروش برابر ۴ منهای ۳٫۲، "
        "یعنی ۰٫۸ میلیارد ریال است."
    )
    question.save(update_fields=["prompt", "explanation", "updated_at"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0051_correct_article_reference_in_expense_question"),
    ]

    operations = [
        migrations.RunPython(
            make_pre_revaluation_book_value_explicit,
            migrations.RunPython.noop,
        ),
    ]

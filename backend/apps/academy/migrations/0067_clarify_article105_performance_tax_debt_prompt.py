from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def clarify_article105_debt_condition(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=7).first()
    if question is None:
        return

    question.prompt = (
        "شرکت «آذر» مشمول نرخ عمومی ماده ۱۰۵ است و تعاونی نیست. درآمد ابرازی مشمول مالیات آن در سال قبل ۲ میلیارد ریال "
        "و در سال جاری ۲٫۶ میلیارد ریال است. بدهی مالیات بر درآمد (عملکرد) سال قبل، اعم از اصل مالیات و جرایم متعلق "
        "با منشأ همان بدهی، به‌طور کامل تسویه شده و اظهارنامه عملکرد سال جاری نیز در مهلت اعلامی سازمان تسلیم شده است. "
        "با فرض نبود نرخ یا مشوق خاص دیگر، اثر تبصره ۷ ماده ۱۰۵ بر نرخ عمومی چیست؟"
    )
    question.is_active = False
    question.save(update_fields=["prompt", "is_active", "updated_at"])

    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0066_clarify_article147_threshold_inclusive"),
    ]

    operations = [
        migrations.RunPython(
            clarify_article105_debt_condition,
            migrations.RunPython.noop,
        ),
    ]

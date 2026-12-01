from django.db import migrations


CONTENT_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"


def correct_article_148_reference_in_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return
    question = Question.objects.filter(content=content, position=1).first()
    if question is None:
        return

    options = list(question.options or [])
    for option in options:
        if option.get("key") == "B":
            option["text"] = (
                "هزینه فقط در صورتی قابل قبول است که عیناً در فهرست هزینه‌های نام‌برده‌شده در ماده ۱۴۸ آمده باشد."
            )
            break
    question.options = options
    question.save(update_fields=["options", "updated_at"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0050_correct_article147_expense_rules"),
    ]

    operations = [
        migrations.RunPython(
            correct_article_148_reference_in_question,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def clarify_article105_lesson_debt_condition(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    old_text = (
        "شرط برخورداری، تسویه بدهی مالیاتی سال قبل "
        "و ارائه اظهارنامه سال جاری در مهلت اعلام‌شده سازمان است."
    )
    new_text = (
        "شرط برخورداری، تسویه بدهی مالیات بر درآمد (عملکرد) سال قبل، "
        "اعم از اصل مالیات و جرایم متعلق با منشأ همان بدهی، "
        "و ارائه اظهارنامه عملکرد سال جاری در مهلت اعلام‌شده سازمان است."
    )

    body = content.body or ""
    if old_text in body:
        content.body = body.replace(old_text, new_text, 1)
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "updated_at",
        ])
    elif new_text not in body:
        raise RuntimeError(
            "Expected Article 105 debt-condition text was not found; "
            "review the lesson before applying this migration."
        )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0067_clarify_article105_performance_tax_debt_prompt"),
    ]

    operations = [
        migrations.RunPython(
            clarify_article105_lesson_debt_condition,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"


def fix_inheritance_death_date_match(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=4).first()
    if question is None:
        return

    old_prefix = "متوفی پس از لازم‌الاجرا شدن اصلاحیه"
    new_prefix = "متوفی در تاریخ ۱/۱/۱۳۹۵ یا پس از آن"
    if old_prefix in question.prompt:
        question.prompt = question.prompt.replace(old_prefix, new_prefix, 1)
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
        ("academy", "0041_clarify_inheritance_death_date"),
    ]

    operations = [
        migrations.RunPython(
            fix_inheritance_death_date_match,
            migrations.RunPython.noop,
        ),
    ]

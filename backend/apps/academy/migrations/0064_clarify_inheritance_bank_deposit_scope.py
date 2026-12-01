from django.db import migrations


CONTENT_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"
MARKER = "تفکیک سپرده‌های بانک‌های مجاز و فاقد مجوز"


def clarify_inheritance_deposit_scope(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    clarification = (
        "\n\n### تفکیک سپرده‌های بانک‌های مجاز و فاقد مجوز\n"
        "نرخ ۳ درصد بند ۱ ماده ۱۷ برای سپرده‌های بانکی و مؤسسات اعتباری مشمول آن است. "
        "بروشور راهنمای سازمان امور مالیاتی، سپرده نزد بانک‌ها و مؤسسات اعتباری فاقد مجوز بانک مرکزی "
        "و بانک‌های خارجی را در توضیح بند ۳ (سایر حقوق مالی) با نرخ ۲ درصد ذکر می‌کند. "
        "بنابراین در سؤال محاسباتی، وصف مجاز بودن بانک/مؤسسه باید تصریح شود و نرخ ۳ درصد را نباید "
        "بدون بررسی وضعیت مؤسسه به همه سپرده‌ها تعمیم داد. این توضیح مبتنی بر بروشور راهنمایی است "
        "و پیش از انتشار نهایی باید با متن رسمی و آخرین دستورالعمل سازمان تطبیق داده شود.\n"
    )
    if MARKER not in content.body:
        content.body = content.body.rstrip() + clarification
        content.save(update_fields=["body", "updated_at"])

    question = Question.objects.filter(content=content, position=4).first()
    if question is not None:
        question.prompt = question.prompt.replace(
            "سپرده بانکی به مبلغ ۲٫۴ میلیارد ریال",
            "سپرده بانکی نزد بانک یا مؤسسه اعتباری مجاز از بانک مرکزی به مبلغ ۲٫۴ میلیارد ریال",
        )
        question.prompt = question.prompt.replace(
            "سپرده بانکی به ارزش ۲٫۴ میلیارد ریال",
            "سپرده بانکی نزد بانک یا مؤسسه اعتباری مجاز از بانک مرکزی به ارزش ۲٫۴ میلیارد ریال",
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
        ("academy", "0063_normalize_academy_source_type_choices"),
    ]

    operations = [
        migrations.RunPython(
            clarify_inheritance_deposit_scope,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "vat-input-credit-exempt-mixed-activities"


def correct_vat_credit_distractor(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=4).first()
    if question is None:
        return

    options = list(question.options or [])
    for option in options:
        if option.get("key") == "A":
            option["text"] = (
                "اعتبار خرید ۱۴۴ میلیون ریال است؛ علاوه بر نهاده کالای مشمول و ماشین‌آلات خط تولید، "
                "مالیات خرید مبلمان اداری نیز به دلیل استفاده در محل فعالیت قابل کسر است."
            )
    question.options = options
    question.rationales = {
        **(question.rationales or {}),
        "A": (
            "نادرست است؛ استفاده از مبلمان در محل فعالیت به‌تنهایی آن را مشمول حکم ویژه ماشین‌آلات خطوط تولید نمی‌کند. "
            "مبلمان در این فرض منحصراً در واحد معاف استفاده شده و مالیات خرید آن قابل اعتبار نیست؛ "
            "بنابراین افزودن ۲۰ میلیون ریال به ۱۲۴ میلیون ریال مبنای قانونی ندارد."
        ),
    }
    question.save(update_fields=["options", "rationales", "updated_at"])

    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0033_add_loss_making_entity_capital_gain_rule"),
    ]

    operations = [
        migrations.RunPython(
            correct_vat_credit_distractor,
            migrations.RunPython.noop,
        ),
    ]

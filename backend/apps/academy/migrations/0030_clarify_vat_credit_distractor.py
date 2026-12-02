from django.db import migrations


CONTENT_SLUG = "vat-input-credit-exempt-mixed-activities"


def clarify_vat_credit_distractor(apps, schema_editor):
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
                "اعتبار خرید ۱۸۰ میلیون ریال است؛ زیرا مالیات نهاده‌های کالای معاف نیز همراه نهاده‌های کالای مشمول "
                "و ماشین‌آلات خط تولید قابل کسر است و فقط مبلمان واحد معاف کنار گذاشته می‌شود."
            )
            break
    question.options = options
    question.rationales = {
        **(question.rationales or {}),
        "A": (
            "نادرست است؛ این محاسبه ۵۶ میلیون ریال مالیات نهاده مصرف‌شده در تولید کالای معاف را نیز به اعتبار اضافه می‌کند. "
            "تبصره ۳ فقط نهاده‌های مربوط به تولید کالای مشمول را می‌پذیرد؛ حکم مستقل تبصره ۴ فقط برای ماشین‌آلات خطوط تولید است."
        ),
    }
    question.save(update_fields=["options", "rationales", "updated_at"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0029_add_integrated_vat_credit_case"),
    ]

    operations = [
        migrations.RunPython(
            clarify_vat_credit_distractor,
            migrations.RunPython.noop,
        ),
    ]

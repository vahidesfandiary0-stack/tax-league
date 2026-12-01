from django.db import migrations


CONTENT_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"


def clarify_inheritance_tax_bases(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=4).first()
    if question is not None:
        question.prompt = (
            "متوفی پس از لازم‌الاجرا شدن اصلاحیه ۱۳۹۴/۰۴/۳۱ قانون مالیات‌های مستقیم فوت کرده و تنها وراث او "
            "یک برادر و یک خواهر هستند. ماترک مورد سؤال فقط شامل سپرده بانکی به مبلغ ۲٫۴ میلیارد ریال "
            "(با احتساب سود متعلق تا تاریخ پرداخت یا ثبت انتقال) و خودروی سواری با بهای اعلامی سازمان امور مالیاتی "
            "به مبلغ ۱٫۵ میلیارد ریال در تاریخ ثبت انتقال به نام وراث است. با فرض نبود معافیت یا حکم خاص، "
            "مالیات این دو قلم با اعمال مواد ۱۷ و ۱۸ و ضریب طبقه وراث چقدر است؟"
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
        ("academy", "0037_mark_republished_depreciation_law_as_secondary"),
    ]

    operations = [
        migrations.RunPython(
            clarify_inheritance_tax_bases,
            migrations.RunPython.noop,
        ),
    ]

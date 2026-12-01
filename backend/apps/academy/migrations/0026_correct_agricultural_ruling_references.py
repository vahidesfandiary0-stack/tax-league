from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"

OLD_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ هیأت عمومی دیوان عدالت اداری درباره نمک‌زنی محصولات کشاورزی، "
    "تصریح شده که تبصره ماده ۹ نه تعریف جامع فرآوری است و نه فهرست حصری همه مصادیق محصولات کشاورزی فرآوری‌نشده؛ "
    "بلکه مواردی را بیان می‌کند که ممکن است در تشخیص معافیت ابهام ایجاد کنند. "
    "مقرره‌ای که نمک‌زنی را از شمول معافیت خارج می‌کرد، ابطال شد."
)

NEW_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ درباره نمک‌زنی محصولات کشاورزی و دادنامه شماره "
    "۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ درباره طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن، "
    "هیأت عمومی اعلام کرد تبصره ماده ۹ تعریف جامع فرآوری یا فهرست حصری محصولات کشاورزی فرآوری‌نشده نیست. "
    "مقرراتی که این عملیات را به‌طور کلی از شمول معافیت خارج می‌کردند، در حدود موضوع آرای یادشده ابطال شدند."
)


def correct_agricultural_ruling_references(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    if OLD_PARAGRAPH in (content.body or ""):
        content.body = content.body.replace(OLD_PARAGRAPH, NEW_PARAGRAPH)
    elif NEW_PARAGRAPH not in (content.body or ""):
        # Keep the lesson review-safe if its historical wording has drifted.
        content.body = (content.body or "").rstrip() + (
            "\n\n### اصلاح ارجاع آرای هیأت عمومی درباره عملیات محصولات کشاورزی\n\n"
            + NEW_PARAGRAPH
        )

    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.confidence = "medium"
    content.save(update_fields=[
        "body", "review_status", "is_active", "reviewer",
        "reviewed_at", "confidence", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0025_update_amended_article_105_scope"),
    ]

    operations = [
        migrations.RunPython(
            correct_agricultural_ruling_references,
            migrations.RunPython.noop,
        ),
    ]

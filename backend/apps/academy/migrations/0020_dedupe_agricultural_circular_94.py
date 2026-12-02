from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"
DUPLICATE_SECTION_MARKER = (
    "### ۶. بخشنامه ۲۰۰/۱۴۰۴/۹۴؛ ابلاغ آرای تکمیلی درباره عملیات خاص"
)
CIRCULAR_TITLE = "بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ سازمان امور مالیاتی"


def remove_duplicate_section_and_unverified_date(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is not None and DUPLICATE_SECTION_MARKER in content.body:
        content.body = content.body.split(DUPLICATE_SECTION_MARKER, 1)[0].rstrip()
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer", "reviewed_at",
            "updated_at",
        ])

    # Circular issue date is known, but its legal effective date has not
    # been independently verified from the signed official instrument.
    Source.objects.filter(
        content__slug=CONTENT_SLUG,
        title=CIRCULAR_TITLE,
    ).update(effective_from=None, is_primary=False)


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0019_agricultural_circular_94_trap"),
    ]

    operations = [
        migrations.RunPython(
            remove_duplicate_section_and_unverified_date,
            migrations.RunPython.noop,
        ),
    ]

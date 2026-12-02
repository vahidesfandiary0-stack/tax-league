from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"
UNVERIFIED_CIRCULARS = (
    "بخشنامه شماره ۲۰۰/۱۴۰۳/۵۵ سازمان امور مالیاتی",
    "بخشنامه شماره ۲۰۰/۱۴۰۴/۹۴ سازمان امور مالیاتی",
)


def clear_unverified_agricultural_dates(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    # This lesson covers several laws, circulars and judgments; the circular
    # issue date is not a single effective date for the whole lesson.
    Content.objects.filter(
        slug=CONTENT_SLUG,
        legal_effective_date="2025-11-18",
    ).update(legal_effective_date=None)

    # Preserve the known publication dates, but do not assert commencement
    # dates until the signed instruments or an express commencement clause
    # have been verified.
    Source.objects.filter(
        content__slug=CONTENT_SLUG,
        title__in=UNVERIFIED_CIRCULARS,
    ).update(effective_from=None, is_primary=False)


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0020_dedupe_agricultural_circular_94"),
    ]

    operations = [
        migrations.RunPython(
            clear_unverified_agricultural_dates,
            migrations.RunPython.noop,
        ),
    ]

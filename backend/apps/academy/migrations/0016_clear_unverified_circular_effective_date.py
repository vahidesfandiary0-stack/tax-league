from django.db import migrations


CONTENT_SLUG = "taxpayer-system-electronic-invoices-and-deductible-costs"
SOURCE_TITLE = "بخشنامه شماره ۲۰۰/۱۴۰۵/۳۲ سازمان امور مالیاتی"


def clear_unverified_effective_date(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if not content:
        return

    # The circular's issue date is known, but its separate effective date
    # has not yet been verified from the signed official text.
    Source.objects.filter(
        content=content,
        title=SOURCE_TITLE,
    ).update(effective_from=None)


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0015_taxpayer_system_1405_circular_32"),
    ]

    operations = [
        migrations.RunPython(
            clear_unverified_effective_date,
            migrations.RunPython.noop,
        ),
    ]

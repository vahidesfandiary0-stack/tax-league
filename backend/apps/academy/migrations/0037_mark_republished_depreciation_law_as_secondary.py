from django.db import migrations


CONTENT_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"
SOURCE_TITLE = "قانون مالیات‌های مستقیم؛ مواد ۱۴۷ و ۱۴۹"


def downgrade_unverified_source_authority(apps, schema_editor):
    Source = apps.get_model("academy", "AcademySource")
    Source.objects.filter(
        content__slug=CONTENT_SLUG,
        title=SOURCE_TITLE,
    ).update(is_primary=False)


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0036_seed_calculations_on_actual_lesson_slugs"),
    ]

    operations = [
        migrations.RunPython(
            downgrade_unverified_source_authority,
            migrations.RunPython.noop,
        ),
    ]

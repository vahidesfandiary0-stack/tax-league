from django.db import migrations


def normalize_guideline_source_type(apps, schema_editor):
    Source = apps.get_model("academy", "AcademySource")
    # "guideline" was seeded by migration 0053 but is not a declared
    # AcademySource.SourceType choice. Preserve the reference as "other".
    Source.objects.filter(source_type="guideline").update(source_type="other")


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0062_add_individual_agricultural_ruling_sources"),
    ]

    operations = [
        migrations.RunPython(
            normalize_guideline_source_type,
            migrations.RunPython.noop,
        ),
    ]

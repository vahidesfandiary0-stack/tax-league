from django.db import migrations


def deactivate_founder_home_slides(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    Slide.objects.using(schema_editor.connection.alias).filter(
        kind="founder"
    ).update(is_active=False)


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0014_exact_founder_slide_copy"),
    ]

    operations = [
        migrations.RunPython(
            deactivate_founder_home_slides,
            migrations.RunPython.noop,
        ),
    ]

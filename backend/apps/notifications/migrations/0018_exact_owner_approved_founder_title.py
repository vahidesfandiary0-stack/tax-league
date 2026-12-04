from django.db import migrations


FOUNDER_TITLE = "بنیانگذار لیگ : وحید اسفندیاری نژاد"


def align_founder_slide_title(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    Slide.objects.using(schema_editor.connection.alias).filter(
        kind="founder"
    ).update(title=FOUNDER_TITLE)


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0017_ensure_default_admin_showcase_message"),
    ]

    operations = [
        migrations.RunPython(
            align_founder_slide_title,
            migrations.RunPython.noop,
        ),
    ]

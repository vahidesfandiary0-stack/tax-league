from django.db import migrations


FOUNDER_DEFAULTS = {
    "title": "بنیانگذار : وحید اسفندیاری نژاد",
    "body": "حسابرس ارشد مالیاتی استان خوزستان",
    "image_url": "https://raqtiva.ir/media/showcase/founder_vahid_esfandiary.jpg",
    "sort_order": 0,
    "is_active": True,
}


def set_owner_founder_content(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    manager = Slide.objects.using(schema_editor.connection.alias)
    founders = manager.filter(kind="founder")
    if founders.exists():
        # Update existing rows without deleting or replacing admin-managed records.
        founders.update(**FOUNDER_DEFAULTS)
    else:
        # Be resilient if an earlier seed was skipped or data was manually repaired.
        manager.create(kind="founder", **FOUNDER_DEFAULTS)


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0013_standard_showcase_order"),
    ]

    operations = [
        migrations.RunPython(set_owner_founder_content, migrations.RunPython.noop),
    ]

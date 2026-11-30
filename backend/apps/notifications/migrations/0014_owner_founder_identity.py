from django.db import migrations


def set_owner_founder_content(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    Slide.objects.using(schema_editor.connection.alias).filter(kind="founder").update(
        title="بنیانگذار : وحید اسفندیاری نژاد",
        body="حسابرس ارشد مالیاتی استان خوزستان",
        image_url="https://raqtiva.ir/media/showcase/founder_vahid_esfandiary.jpg",
        sort_order=0,
        is_active=True,
    )


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0013_standard_showcase_order"),
    ]

    operations = [
        migrations.RunPython(set_owner_founder_content, migrations.RunPython.noop),
    ]

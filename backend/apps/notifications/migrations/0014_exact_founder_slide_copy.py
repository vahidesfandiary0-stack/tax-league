from django.db import migrations


FOUNDER_TITLE = "بنیانگذار: وحید اسفندیاری نژاد"
FOUNDER_BODY = "حسابرس ارشد مالیاتی استان خوزستان"


def set_exact_founder_copy(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    Slide.objects.using(schema_editor.connection.alias).filter(
        kind="founder"
    ).update(
        title=FOUNDER_TITLE,
        body=FOUNDER_BODY,
        sort_order=0,
        is_active=True,
    )


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0013_standard_showcase_order"),
    ]

    operations = [
        migrations.RunPython(set_exact_founder_copy, migrations.RunPython.noop),
    ]

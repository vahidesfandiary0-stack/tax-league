from django.db import migrations, models


def set_standard_showcase_order(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    db = schema_editor.connection.alias
    standard = [
        ("founder", 0),
        ("logo", 1),
        ("exam_countdown", 2),
    ]
    for kind, position in standard:
        Slide.objects.using(db).filter(kind=kind).order_by("pk").update(
            sort_order=position
        )

    extra_slides = (
        Slide.objects.using(db)
        .exclude(kind__in=[kind for kind, _ in standard])
        .order_by("sort_order", "pk")
    )
    for position, slide in enumerate(extra_slides, start=3):
        Slide.objects.using(db).filter(pk=slide.pk).update(sort_order=position)


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0012_showcase_image_permissions"),
    ]

    operations = [
        migrations.AlterField(
            model_name="showcaseslide",
            name="sort_order",
            field=models.PositiveSmallIntegerField(default=3),
        ),
        migrations.RunPython(set_standard_showcase_order, migrations.RunPython.noop),
    ]

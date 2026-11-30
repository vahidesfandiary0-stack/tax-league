from django.db import migrations, models


def ensure_founder_slide(apps, schema_editor):
    ShowcaseSlide = apps.get_model("notifications", "ShowcaseSlide")
    ShowcaseSlide.objects.using(schema_editor.connection.alias).update_or_create(
        kind="founder",
        defaults={
            "title": "بنیانگذار لیگ : وحید اسفندیاری نژاد",
            "body": "",
            "image_url": "",
            "sort_order": 0,
            "duration_seconds": 5,
            "is_active": True,
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0010_remove_founder_showcase"),
    ]

    operations = [
        migrations.AlterField(
            model_name="showcaseslide",
            name="kind",
            field=models.CharField(
                choices=[
                    ("founder", "معرفی بنیان‌گذار"),
                    ("logo", "لوگوی لیگ"),
                    ("message", "پیام مدیریتی"),
                    ("advertisement", "تبلیغات"),
                    ("exam_countdown", "شمارش معکوس آزمون رسمی"),
                ],
                max_length=20,
            ),
        ),
        migrations.RunPython(ensure_founder_slide, migrations.RunPython.noop),
    ]

from django.db import migrations, models


def remove_founder_showcase_slides(apps, schema_editor):
    ShowcaseSlide = apps.get_model("notifications", "ShowcaseSlide")
    ShowcaseSlide.objects.using(schema_editor.connection.alias).filter(
        kind="founder"
    ).delete()


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0009_seed_admin_managed_countdown_slide"),
    ]

    operations = [
        migrations.RunPython(remove_founder_showcase_slides, migrations.RunPython.noop),
        migrations.AlterField(
            model_name="showcaseslide",
            name="kind",
            field=models.CharField(
                choices=[
                    ("logo", "لوگوی لیگ"),
                    ("message", "پیام مدیریتی"),
                    ("advertisement", "تبلیغات"),
                    ("exam_countdown", "شمارش معکوس آزمون رسمی"),
                ],
                max_length=20,
            ),
        ),
    ]

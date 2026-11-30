from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0009_seed_admin_managed_countdown_slide"),
    ]

    operations = [
        # Keep legacy founder slides; 0011 restores the founder choice explicitly.
        migrations.RunPython(migrations.RunPython.noop, migrations.RunPython.noop),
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

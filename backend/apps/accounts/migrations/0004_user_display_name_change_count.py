from django.db import migrations, models


def initialize_name_change_count(apps, schema_editor):
    User = apps.get_model("accounts", "User")
    User.objects.exclude(display_name="").update(display_name_change_count=1)


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0003_user_city_verification"),
    ]

    operations = [
        migrations.AddField(
            model_name="user",
            name="display_name_change_count",
            field=models.PositiveSmallIntegerField(default=0),
        ),
        migrations.RunPython(
            initialize_name_change_count,
            migrations.RunPython.noop,
        ),
    ]

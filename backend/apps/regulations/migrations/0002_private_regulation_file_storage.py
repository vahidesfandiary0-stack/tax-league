from django.db import migrations, models
import apps.regulations.storage


class Migration(migrations.Migration):
    dependencies = [
        ("regulations", "0001_initial"),
    ]

    operations = [
        migrations.AlterField(
            model_name="regulationversion",
            name="original_file",
            field=models.FileField(
                blank=True,
                storage=apps.regulations.storage.PrivateRegulationStorage(),
                upload_to="private-regulations/%Y/%m/",
            ),
        ),
    ]

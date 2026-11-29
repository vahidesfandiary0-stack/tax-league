import apps.notifications.models
import django.core.files.storage
import django.core.validators
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0011_restore_founder_home_slide"),
    ]

    operations = [
        migrations.AlterField(
            model_name="showcaseslide",
            name="image",
            field=models.ImageField(
                blank=True,
                storage=django.core.files.storage.FileSystemStorage(
                    directory_permissions_mode=493,
                    file_permissions_mode=420,
                ),
                upload_to="showcase/",
                validators=[
                    django.core.validators.FileExtensionValidator(["jpg", "jpeg", "png", "webp"]),
                    apps.notifications.models.validate_showcase_image_size,
                ],
            ),
        ),
    ]

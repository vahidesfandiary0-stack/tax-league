from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0001_initial"),
    ]

    operations = [
        migrations.AddField(
            model_name="user",
            name="province",
            field=models.CharField(blank=True, default="", max_length=32, verbose_name="استان"),
        ),
        migrations.AddField(
            model_name="user",
            name="province_verified",
            field=models.BooleanField(default=False, verbose_name="استان تأیید شده"),
        ),
        migrations.AddField(
            model_name="user",
            name="province_verified_at",
            field=models.DateTimeField(blank=True, null=True, verbose_name="زمان تأیید استان"),
        ),
        migrations.AddField(
            model_name="user",
            name="province_verified_by",
            field=models.ForeignKey(
                blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL,
                related_name="verified_province_profiles", to=settings.AUTH_USER_MODEL,
                verbose_name="مدیر تأییدکننده استان",
            ),
        ),
        migrations.AddField(
            model_name="user",
            name="city",
            field=models.CharField(blank=True, default="", max_length=64, verbose_name="شهر"),
        ),
        migrations.AddField(
            model_name="user",
            name="city_verified",
            field=models.BooleanField(default=False, verbose_name="شهر تأیید شده"),
        ),
        migrations.AddField(
            model_name="user",
            name="city_verified_at",
            field=models.DateTimeField(blank=True, null=True, verbose_name="زمان تأیید شهر"),
        ),
        migrations.AddField(
            model_name="user",
            name="city_verified_by",
            field=models.ForeignKey(
                blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL,
                related_name="verified_city_profiles", to=settings.AUTH_USER_MODEL,
                verbose_name="مدیر تأییدکننده شهر",
            ),
        ),
    ]

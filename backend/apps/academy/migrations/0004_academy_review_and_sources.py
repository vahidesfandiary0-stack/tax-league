import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


def approve_existing_active_content(apps, schema_editor):
    AcademyContent = apps.get_model("academy", "AcademyContent")
    AcademyContent.objects.filter(is_active=True).update(review_status="approved")


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0003_academycontent"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.AddField(
            model_name="academycontent", name="trap_type",
            field=models.CharField(blank=True, max_length=120),
        ),
        migrations.AddField(
            model_name="academycontent", name="learning_objectives",
            field=models.JSONField(blank=True, default=list),
        ),
        migrations.AddField(
            model_name="academycontent", name="review_status",
            field=models.CharField(choices=[("draft", "پیش‌نویس"), ("in_review", "در انتظار بازبینی"), ("approved", "تأییدشده"), ("rejected", "ردشده")], db_index=True, default="draft", max_length=12),
        ),
        migrations.AddField(
            model_name="academycontent", name="confidence",
            field=models.CharField(choices=[("high", "اطمینان بالا"), ("medium", "اطمینان متوسط"), ("low", "نیازمند بررسی بیشتر")], default="medium", max_length=8),
        ),
        migrations.AddField(
            model_name="academycontent", name="reviewer",
            field=models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="reviewed_academy_contents", to=settings.AUTH_USER_MODEL),
        ),
        migrations.AddField(
            model_name="academycontent", name="reviewed_at",
            field=models.DateTimeField(blank=True, null=True),
        ),
        migrations.AddField(
            model_name="academycontent", name="review_notes",
            field=models.TextField(blank=True),
        ),
        migrations.RunPython(approve_existing_active_content, migrations.RunPython.noop),
        migrations.CreateModel(
            name="AcademySource",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("source_type", models.CharField(choices=[("law", "قانون"), ("bylaw", "آیین‌نامه"), ("circular", "بخشنامه"), ("ruling", "رأی یا نظریه"), ("other", "سایر منابع")], max_length=12)),
                ("title", models.CharField(max_length=300)),
                ("citation", models.CharField(blank=True, max_length=300)),
                ("url", models.URLField(max_length=1500)),
                ("published_on", models.DateField(blank=True, null=True)),
                ("effective_from", models.DateField(blank=True, null=True)),
                ("effective_until", models.DateField(blank=True, null=True)),
                ("is_primary", models.BooleanField(default=False)),
                ("notes", models.TextField(blank=True)),
                ("position", models.PositiveSmallIntegerField(default=0)),
                ("content", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="sources", to="academy.academycontent")),
            ],
            options={"ordering": ["position", "-is_primary", "pk"]},
        ),
    ]

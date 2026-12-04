from django.db import migrations


def ensure_default_admin_message(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    manager = Slide.objects.using(schema_editor.connection.alias)
    # Migration 0016 is already recorded in some deployed databases even
    # though its admin-message row is absent. Create only when missing, and
    # preserve any message the league manager has already configured.
    manager.get_or_create(
        kind="message",
        defaults={
            "title": "پیام مدیریت لیگ",
            "body": "اطلاعیه‌ها و پیام‌های مهم لیگ از این بخش اعلام می‌شود.",
            "sort_order": 2,
            "duration_seconds": 8,
            "is_active": True,
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("notifications", "0016_restore_owner_approved_home_showcase"),
    ]

    operations = [
        migrations.RunPython(
            ensure_default_admin_message,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


def configure_default_showcase(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    manager = Slide.objects.using(schema_editor.connection.alias)
    manager.update_or_create(kind="founder", defaults={
        "title": "بنیانگذار: وحید اسفندیاری نژاد",
        "body": "حسابرس ارشد مالیاتی استان خوزستان",
        "sort_order": 0, "duration_seconds": 8, "is_active": True,
    })
    manager.update_or_create(kind="logo", defaults={
        "title": "لوگوی لیگ نخبگان مالیاتی",
        "body": "رقابت کن، رتبه بگیر، نخبه شو!",
        "sort_order": 1, "duration_seconds": 8, "is_active": True,
    })
    manager.update_or_create(kind="message", defaults={
        "title": "پیام مدیریت لیگ",
        "body": "اطلاعیه‌ها و پیام‌های مهم لیگ از این بخش اعلام می‌شود.",
        "sort_order": 2, "duration_seconds": 8, "is_active": True,
    })
    manager.update_or_create(kind="exam_countdown", defaults={
        "title": "شمارش معکوس آزمون بعدی",
        "sort_order": 3, "duration_seconds": 8, "is_active": True,
    })


class Migration(migrations.Migration):
    dependencies = [("notifications", "0015_keep_founder_off_home_showcase")]
    operations = [migrations.RunPython(configure_default_showcase, migrations.RunPython.noop)]

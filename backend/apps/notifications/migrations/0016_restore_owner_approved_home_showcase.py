from django.db import migrations

FOUNDER_TITLE = "بنیانگذار: وحید اسفندیاری نژاد"
FOUNDER_BODY = "حسابرس ارشد مالیاتی استان خوزستان"
FOUNDER_IMAGE_URL = "https://raqtiva.ir/media/showcase/founder-new.jpg"


def configure_default_showcase(apps, schema_editor):
    Slide = apps.get_model("notifications", "ShowcaseSlide")
    manager = Slide.objects.using(schema_editor.connection.alias)
    manager.update_or_create(kind="founder", defaults={
        "title": FOUNDER_TITLE, "body": FOUNDER_BODY,
        "image_url": FOUNDER_IMAGE_URL, "sort_order": 0,
        "duration_seconds": 8, "is_active": True,
    })
    manager.update_or_create(kind="logo", defaults={
        "title": "لوگوی لیگ نخبگان مالیاتی",
        "body": "رقابت کن، رتبه بگیر، نخبه شو!",
        "sort_order": 1, "duration_seconds": 8, "is_active": True,
    })
    manager.update_or_create(kind="exam_countdown", defaults={
        "title": "شمارش معکوس آزمون بعدی",
        "sort_order": 2, "duration_seconds": 8, "is_active": True,
    })


class Migration(migrations.Migration):
    dependencies = [("notifications", "0015_keep_founder_off_home_showcase")]
    operations = [migrations.RunPython(configure_default_showcase, migrations.RunPython.noop)]

from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"
SOURCE_TITLE = "قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰"


def mark_republished_agricultural_law_as_secondary(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    source = Source.objects.filter(
        content=content,
        title=SOURCE_TITLE,
    ).first()
    if source is None:
        return

    source.is_primary = False
    source.notes = (
        "این پیوند به نسخه بازنشرشده PDF اشاره دارد و مرجع اولیه صادرکننده/روزنامه رسمی نیست. "
        "تا زمان ثبت پیوند رسمی قانون، این رکورد نباید منبع اولیه تلقی شود."
    )
    source.save(update_fields=["is_primary", "notes"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0038_clarify_inheritance_tax_base_dates"),
    ]

    operations = [
        migrations.RunPython(
            mark_republished_agricultural_law_as_secondary,
            migrations.RunPython.noop,
        ),
    ]

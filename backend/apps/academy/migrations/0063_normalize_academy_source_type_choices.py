from django.db import migrations


def normalize_guideline_source_type(apps, schema_editor):
    Source = apps.get_model("academy", "AcademySource")
    # "guideline" was seeded by migration 0053 but is not a declared
    # AcademySource.SourceType choice. Preserve the reference as "other".
    Source.objects.filter(source_type="guideline").update(source_type="other")
    Source.objects.filter(
        content__slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes",
        title="راهنمای سازمان امور مالیاتی درباره اظهارنامه و کسر دیون موضوع ماده ۲۶",
    ).update(
        notes=(
            "بروشور «آشنایی با قانون و مقررات مالیات بر ارث» با نشان و نام سازمان امور مالیاتی، "
            "معاونت درآمدهای مالیاتی و دفتر امور مؤدیان و خدمات مالیاتی، شهریور ۱۴۰۳؛ "
            "نسخه بررسی‌شده بازنشرشده روی دامنه ثالث intatsp.ir میزبانی شده و نسخه مستقیم از دامنه رسمی سازمان "
            "در این بازبینی دریافت نشده است. منبع راهنمایی ثانویه است، نه متن قانون یا بخشنامه اولیه."
        )
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0062_add_individual_agricultural_ruling_sources"),
    ]

    operations = [
        migrations.RunPython(
            normalize_guideline_source_type,
            migrations.RunPython.noop,
        ),
    ]

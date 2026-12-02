from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"


def add_individual_agricultural_ruling_sources(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    records = [
        {
            "title": "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ هیأت عمومی؛ طعم‌دارکردن با افزودنی، خردکردن و پودرکردن",
            "citation": "دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴؛ ابطال بخشنامه ۲۰۰/۱۴۰۳/۱۶ از تاریخ صدور",
            "url": "https://hoghogh.ai/case-law/ابطال-بخشنامه-شماره-۲۰۰-۱۴۰۳-۱۶-مورخ-۱۴۰۳-۷-۲۲-رییس-کل-سازمان-امور-140431390000956218",
            "position": 6,
            "notes": "متن کامل بازنشرشده در پایگاه حقوقی ثانویه؛ نسخه رسمی دادنامه از پایگاه دیوان عدالت اداری در این بازبینی مستقیماً دریافت نشده است. موضوع این رأی، محدودسازی حصری معافیت درباره طعم‌دارکردن با افزودنی، خردکردن و پودرکردن در بخشنامه ۲۰۰/۱۴۰۳/۱۶ است؛ تاریخ انتشار رسمی و تاریخ لازم‌الاجرا در این رکورد حدس زده نشده‌اند.",
        },
        {
            "title": "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ هیأت عمومی؛ نمک‌زنی محصولات کشاورزی",
            "citation": "دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱؛ ابطال بند ۲ نامه ۲۱۲/۱۷۱۱۲/ص از تاریخ صدور",
            "url": "https://hoghogh.ai/case-law/ابطال-بند-۲-نامه-شماره-۲۱۲-۱۷۱۱۲ص-مورخ-۱۴۰۲-۹-۱۴-مدیرکل-دفتر-حقوقی-و-140431390001616425",
            "position": 7,
            "notes": "متن کامل بازنشرشده در پایگاه حقوقی ثانویه؛ نسخه رسمی دادنامه از پایگاه دیوان عدالت اداری در این بازبینی مستقیماً دریافت نشده است. موضوع این رأی، ابطال بند ۲ نامه ۲۱۲/۱۷۱۱۲/ص درباره خارج دانستن نمک‌زنی از معافیت است؛ تاریخ انتشار رسمی و تاریخ لازم‌الاجرا در این رکورد حدس زده نشده‌اند.",
        },
    ]
    for record in records:
        Source.objects.get_or_create(
            content=content,
            title=record["title"],
            defaults={
                "source_type": "ruling",
                "citation": record["citation"],
                "url": record["url"],
                "published_on": None,
                "effective_from": None,
                "is_primary": False,
                "position": record["position"],
                "notes": record["notes"],
            },
        )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0061_clarify_taxpayer_bank_transfer_year_end_rule"),
    ]

    operations = [
        migrations.RunPython(
            add_individual_agricultural_ruling_sources,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"
SOURCE_TITLE = "قانون مالیات بر سوداگری و سفته‌بازی مصوب ۱۴۰۴/۰۴/۰۸؛ ماده ۲۰ و ماده ۲۸"


def point_to_full_text_pdf_copy(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return
    source = Source.objects.filter(content=content, title=SOURCE_TITLE).first()
    if source is None:
        return

    source.url = (
        "https://www.ekhtebar.ir/wp-content/uploads/2025/08/"
        "%D9%82%D8%A7%D9%86%D9%88%D9%86-%D9%85%D8%A7%D9%84%DB%8C%D8%A7%D8%AA-%D8%A8%D8%B1-%D8%B3%D9%88%D8%AF%D8%A7%DA%AF%D8%B1%DB%8C-%D9%88-%D8%B3%D9%81%D8%AA%D9%87-%D8%A8%D8%A7%D8%B2%DB%8C-2.pdf"
    )
    source.is_primary = False
    source.notes = (
        "نسخه PDF کامل متن قانون در بازبینی قابل دریافت و با مواد ۲۰ و ۲۸ تطبیق شد؛ "
        "اما فایل روی میزبان حقوقی ثانویه (اختبار) قرار دارد و نه مستقیماً روی روزنامه رسمی یا پایگاه مجلس. "
        "بنابراین منبع همچنان primary محسوب نمی‌شود. تاریخ تصویب مجلس ۱۴۰۴/۰۴/۰۸ و تأیید شورای نگهبان ۱۴۰۴/۰۴/۳۱ "
        "از متن PDF استخراج شده‌اند؛ تاریخ انتشار رسمی و لازم‌الاجرا شدن در این رکورد عمداً خالی است تا از حدس جلوگیری شود. "
        "ماده ۲۸ اجرای ماده ۱۰ همین قانون و برخی تکالیف صورتحساب را بیست ماه پس از لازم‌الاجرا شدن مقرر می‌کند؛ "
        "تبصره ۸ ماده ۱۰۵ شرط استقرار بستر اجرایی را جداگانه دارد."
    )
    source.save(update_fields=["url", "is_primary", "notes", "updated_at"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0058_add_article105_rate_reduction_trap"),
    ]

    operations = [
        migrations.RunPython(point_to_full_text_pdf_copy, migrations.RunPython.noop),
    ]

from datetime import date

from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def clarify_cgt_transition_and_source(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    marker = "### ۹. زمان‌بندی اجرای قانون مالیات بر سوداگری؛ ماده ۲۸ را با ماده ۲۰ خلط نکنید"
    section = (
        "\n\n" + marker + "\n\n"
        "قانون مالیات بر سوداگری و سفته‌بازی در ۱۴۰۴/۰۴/۰۸ تصویب و در ۱۴۰۴/۰۴/۳۱ به تأیید شورای نگهبان رسیده است. "
        "ماده ۲۰ همین قانون، تبصره‌های ۸ تا ۱۴ را به ماده ۱۰۵ قانون مالیات‌های مستقیم اضافه می‌کند. "
        "در تبصره ۸ ماده ۱۰۵، شمول مالیات بر عایدی سرمایه نسبت به دارایی موضوع بند (۱) ماده ۴۶ به «استقرار بستر اجرایی ماده ۱۶ مکرر» گره خورده است؛ "
        "پس صرف تصویب یا ابلاغ قانون را با تاریخ آغاز اخذ مالیات از انتقال دارایی یکی نگیرید.\n\n"
        "ماده ۲۸ قانون مالیات بر سوداگری، اجرای حکم ماده ۱۰ همان قانون و الزام صدور صورتحساب الکترونیکی برای مؤدیانی را که به موجب مواد ۳ و ۴ مشمول می‌شوند، "
        "از بیست ماه پس از لازم‌الاجرا شدن قانون مقرر کرده است. عبارت «ماده ۱۰ این قانون» در ماده ۲۸، ماده ۱۰ قانون مالیات بر سوداگری است؛ "
        "این عبارت را نباید به‌اشتباه به «ماده ۱۰۵ قانون مالیات‌های مستقیم» نسبت داد. همچنین از ماده ۲۸ به‌تنهایی نتیجه نگیرید که تمام اصلاحات ماده ۲۰ "
        "در یک تاریخ واحد و مستقل از شرط استقرار بستر اجرا می‌شوند.\n\n"
        "برای پرونده واقعی، چهار تاریخ را جدا ثبت کنید: (۱) تاریخ انتشار رسمی و لازم‌الاجرا شدن قانون، (۲) تاریخ استقرار و اعلام عمومی بستر اجرایی ماده ۱۶ مکرر، "
        "(۳) تاریخ تملک دارایی و نوع سند آن، و (۴) تاریخ و نوبت انتقال. در نبود اعلام رسمی استقرار بستر یا آیین‌نامه لازم، تاریخ اجرایی را حدس نزنید "
        "و محاسبه قطعی مالیات بر عایدی سرمایه را به‌عنوان قاعده جاری ارائه نکنید.\n\n"
        "**یادداشت منبع:** متن قانون از بازنشر کامل قانون مصوب و تاریخ تأیید شورای نگهبان کنترل شده است؛ نسخه PDF ابلاغی/روزنامه رسمی و اعلامیه رسمی استقرار بستر "
        "در این مرحله مستقیماً دریافت نشده‌اند. بنابراین منبع همچنان ثانویه است و تاریخ انتشار رسمی و تاریخ لازم‌الاجرا شدن در این درس عمداً قطعی‌سازی نشده است."
    )
    body = content.body or ""
    if marker not in body:
        content.body = body.rstrip() + section
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.confidence = "medium"
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "confidence", "updated_at",
        ])

    title = "قانون مالیات بر سوداگری و سفته‌بازی مصوب ۱۴۰۴/۰۴/۰۸؛ ماده ۲۰ و ماده ۲۸"
    Source.objects.get_or_create(
        content=content,
        title=title,
        defaults={
            "source_type": "law",
            "citation": "قانون مالیات بر سوداگری و سفته‌بازی؛ مصوب مجلس ۱۴۰۴/۰۴/۰۸؛ تأیید شورای نگهبان ۱۴۰۴/۰۴/۳۱؛ به‌ویژه مواد ۲۰ و ۲۸",
            "url": "https://www.ekhtebar.ir/قانون-مالیات-بر-سوداگری-و-سفتهبازی/",
            "published_on": date(2025, 6, 29),
            "effective_from": None,
            "is_primary": False,
            "position": 7,
            "notes": (
                "بازنشر کامل قانون؛ تاریخ تصویب مجلس و تأیید شورای نگهبان در متن منبع درج شده است. "
                "نسخه PDF ابلاغی و تاریخ انتشار در روزنامه رسمی در این بازبینی مستقلاً دریافت نشده؛ "
                "بنابراین تاریخ لازم‌الاجرا شدن عمداً خالی مانده است. ماده ۲۸، ماده ۱۰ همین قانون را به تأخیر می‌اندازد، "
                "نه ماده ۱۰۵ قانون مالیات‌های مستقیم؛ تبصره ۸ ماده ۱۰۵ شرط استقرار بستر اجرایی را جداگانه مقرر می‌کند."
            ),
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0056_clarify_vat_ruling_scope_and_record_primary_law"),
    ]

    operations = [
        migrations.RunPython(
            clarify_cgt_transition_and_source,
            migrations.RunPython.noop,
        ),
    ]

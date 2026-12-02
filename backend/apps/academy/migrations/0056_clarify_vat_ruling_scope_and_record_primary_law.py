from datetime import date

from django.db import migrations


CONTENT_SLUG = "vat-input-credit-exempt-mixed-activities"


def clarify_ruling_scope_and_record_law_sources(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    marker = "### ۸. دام استنادی در دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰"
    addition = (
        "\n\n" + marker + "\n\n"
        "در استناد به دادنامه ۱۴۰۴۳۱۳۹۰۰۰۳۰۰۳۶۳۰، دو سطح را از هم جدا کنید: "
        "در متن استدلال رأی، عبارت «ماشین‌آلات و تجهیزات خطوط تولید» در بحث تضمین‌های واردات آمده است؛ "
        "اما موضوع خواسته و منطوق ابطال، بند ۲ و تبصره بند ۶ دستورالعمل ۲۰۰/۱۴۰۲/۵۱۲ و شرایط آزادسازی تضمین‌هاست "
        "(دادنامه، بندهای پایانی). رأی، بند ۴ دستورالعمل را ابطال نکرده و به‌تنهایی یک قاعده عام برای اعتبار مالیاتی "
        "هر نوع تجهیز یا لوازم جانبی ایجاد نمی‌کند.\n\n"
        "برای تعیین اعتبار خرید، متن تبصره ۴ ماده ۸ و بند ۴ دستورالعمل ۵۱۲ را جداگانه بخوانید: "
        "حکم ویژه تبصره ۴ درباره «ماشین‌آلات خطوط تولید» است؛ تبصره بند ۴ دستورالعمل، تجهیزات را از تسری این حکم ویژه "
        "خارج می‌کند و آن‌ها را تابع قواعد عمومی تبصره‌های ۲ و ۳ می‌داند. بنابراین از عبارت کلی رأی در بحث تضمین‌ها، "
        "نباید نتیجه گرفت که هر تجهیز مرتبط با خط تولید، بدون بررسی نوع مصرف، اعتبار مستقل تبصره ۴ دارد.\n\n"
        "از سوی دیگر، رأی ۱۴۰۱/۰۸/۱۷ شماره ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ درباره نامه ۲۰۰۳۲/۲۱۰/ص، اطلاق حق تبصره ۴ را در برابر "
        "ارجاع به دستورالعمل سابق حفظ کرده است. آن رأی نیز باید در محدوده نامه ابطال‌شده و ماشین‌آلات خطوط تولید خوانده شود، "
        "نه به‌عنوان مجوز اعتبار خودکار تمام تجهیزات.\n\n"
        "**وضعیت منابع:** متن قانون از پایگاه ملی قوانین و مقررات و متن دو رأی از بازنشر حقوقی ثبت شده‌اند؛ "
        "دسترسی مستقیم به فایل قانون در زمان بازبینی با خطای دسترسی روبه‌رو شد. بنابراین تا تطبیق نسخه‌های رسمی قابل دریافت، "
        "رکوردهای مربوط در فهرست منابع به‌عنوان غیر اولیه علامت‌گذاری می‌شوند."
    )
    body = content.body or ""
    if marker not in body:
        content.body = body.rstrip() + addition
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.confidence = "medium"
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "confidence", "updated_at",
        ])

    law_title = "قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰؛ ماده ۸ و تبصره‌های ۲ تا ۵"
    Source.objects.get_or_create(
        content=content,
        title=law_title,
        defaults={
            "source_type": "law",
            "citation": "قانون مالیات بر ارزش افزوده مصوب ۱۴۰۰/۰۳/۰۲؛ ابلاغ ۱۴۰۰/۰۴/۱۳؛ ماده ۸ و تبصره‌های ۲ تا ۵",
            "url": "https://qavanin.ir/Law/TreeText/?IDS=17874811672232780652",
            "published_on": date(2021, 7, 4),
            "effective_from": date(2022, 1, 3),
            "is_primary": False,
            "position": 1,
            "notes": (
                "نشانی پایگاه ملی قوانین و مقررات کشور است؛ دریافت مستقیم صفحه در بازبینی با timeout روبه‌رو شد. "
                "متن ماده ۸ با بازنشرهای قانون و متن PDF مصوب مجلس تطبیق اولیه شده، اما تا دریافت مستقیم نسخه رسمی "
                "این رکورد primary محسوب نمی‌شود."
            ),
        },
    )

    ruling_title = "دادنامه ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ هیأت عمومی دیوان عدالت اداری"
    Source.objects.get_or_create(
        content=content,
        title=ruling_title,
        defaults={
            "source_type": "ruling",
            "citation": "دادنامه شماره ۱۴۰۱۰۹۹۷۰۹۰۵۸۱۱۴۲۲ مورخ ۱۴۰۱/۰۸/۱۷؛ ابطال نامه ۲۰۰۳۲/۲۱۰/ص در حد مغایرت با تبصره ۴ ماده ۸",
            "url": "https://hoghogh.ai/case-law/نامه-شماره-۲۰۰۳۲-۲۱۰-ص-مورخ-۱۴۰۰-۱۲-۲۸-سرپرست-معاونت-حقوقی-و-فنی-مالیاتی-سازمان-امور-مالیاتی-کشور-140109970905811422",
            "published_on": date(2022, 11, 8),
            "effective_from": None,
            "is_primary": False,
            "position": 8,
            "notes": (
                "بازنشر متن دادنامه؛ نسخه رسمی از پایگاه دیوان یا روزنامه رسمی در این بازبینی دریافت نشده است. "
                "رأی ناظر به نامه ۲۰۰۳۲/۲۱۰/ص و عدم امکان نادیده گرفتن اطلاق تبصره ۴ ماده ۸ درباره ماشین‌آلات خطوط تولید است؛ "
                "از آن حکم عام درباره همه تجهیزات استنباط نشود."
            ),
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0055_clarify_article22_penalty_overlap"),
    ]

    operations = [
        migrations.RunPython(
            clarify_ruling_scope_and_record_law_sources,
            migrations.RunPython.noop,
        ),
    ]

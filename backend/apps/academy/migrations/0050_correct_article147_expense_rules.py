from datetime import date

from django.db import migrations


CONTENT_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"
BASE_SOURCE_TITLE = "قانون مالیات‌های مستقیم؛ مواد ۱۴۷ و ۱۴۹"


def correct_article_147_and_threshold(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    old = (
        "همچنین هر هزینه‌ای که در متن ماده ۱۴۷ نام برده نشده، لزوماً مردود نیست؛ "
        "تبصره ۱ امکان پذیرش هزینه‌های دیگری را که مربوط به تحصیل درآمد تشخیص داده می‌شوند، "
        "با پیشنهاد سازمان و تصویب وزیر اقتصاد پیش‌بینی کرده است."
    )
    corrected = (
        "همچنین هر هزینه‌ای که در فهرست ماده ۱۴۸ نام برده نشده، لزوماً مردود نیست؛ "
        "تبصره ۱ ماده ۱۴۸ امکان پذیرش هزینه‌های دیگری را که مربوط به تحصیل درآمد مؤسسه تشخیص داده می‌شوند، "
        "با پیشنهاد سازمان امور مالیاتی و تصویب وزیر امور اقتصادی و دارایی پیش‌بینی کرده است. "
        "این حکم در ماده ۱۴۸ است، نه تبصره ۱ ماده ۱۴۷."
    )
    if old in body:
        body = body.replace(old, corrected)

    marker = "### ۱-۱. دو محدودیت تکمیلی ماده ۱۴۷"
    addition = (
        "\n\n" + marker + "\n\n"
        "دو حکم مهم ماده ۱۴۷ در متن اولیه درس باید جداگانه دیده شوند:\n"
        "- **تبصره ۲ ماده ۱۴۷:** هزینه‌های مربوط به درآمدهایی که طبق قانون معاف از مالیات، مشمول نرخ صفر یا مشمول نرخ مقطوع هستند، هزینه قابل قبول مالیاتی شناخته نمی‌شوند. بنابراین صرف داشتن فاکتور و ارتباط کلی با فعالیت کافی نیست؛ باید رابطه هزینه با نوع درآمد نیز روشن باشد.\n"
        "- **تبصره ۳ ماده ۱۴۷:** هزینه پرداختیِ غیرتهاتری که از حدنصاب مقرر بیشتر است، باید از طریق سامانه بانکی پرداخت یا تسویه شود. مبلغ پایه مندرج در متن قانون ۵۰ میلیون ریال بوده، اما حدنصاب با تصویب‌نامه شماره ۱۵۷۵۷۰/ت۶۴۶۹۷هـ مورخ ۱۴۰۴/۰۹/۱۸ به ۴۰۰ میلیون ریال تعدیل شده است. مطابق ابلاغیه شماره ۱۷۲۸۳ مورخ ۱۴۰۴/۰۹/۱۶، حدنصاب جدید برای صاحبان مشاغل و اشخاص حقوقی با سال مالی آغازشونده از ۱۴۰۵/۰۱/۰۱ قابل اعمال اعلام شده است. برای سنوات قبل، حدنصاب و تاریخ اجرای همان سال باید جداگانه کنترل شود.\n\n"
        "این دو محدودیت را با تبصره ۱ ماده ۱۴۸ خلط نکنید: تبصره ۲ ماده ۱۴۷ درباره هزینه‌های مربوط به درآمد معاف/نرخ صفر/نرخ مقطوع است؛ تبصره ۳ ماده ۱۴۷ درباره مسیر پرداخت هزینه‌های غیرتهاتری بالاتر از حدنصاب است؛ و تبصره ۱ ماده ۱۴۸ درباره امکان پذیرش سایر هزینه‌های مربوط به تحصیل درآمد با طی تشریفات مقرر است."
    )
    if marker not in body:
        body = body.rstrip() + addition

    content.body = body
    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.confidence = "medium"
    content.save(update_fields=[
        "body", "review_status", "is_active", "reviewer",
        "reviewed_at", "confidence", "updated_at",
    ])

    base = Source.objects.filter(
        content=content, title=BASE_SOURCE_TITLE
    ).first()
    if base:
        base.is_primary = False
        base.url = "https://dadyar.org/library/laws/direct-taxes-law-1366"
        base.notes = (
            "بازنشر متن تنقیحی قانون؛ منبع اولیه رسمی محسوب نمی‌شود. "
            "مواد ۱۴۷، ۱۴۸ و ۱۴۹ و اصلاحات مرتبط باید پیش از تأیید نهایی با پایگاه ملی قوانین و روزنامه رسمی تطبیق داده شوند."
        )
        base.save(update_fields=["is_primary", "url", "notes"])

    Source.objects.get_or_create(
        content=content,
        title="تصویب‌نامه تعدیل حدنصاب تبصره ۳ ماده ۱۴۷ به ۴۰۰ میلیون ریال",
        defaults={
            "source_type": "bylaw",
            "citation": "تصویب‌نامه شماره ۱۵۷۵۷۰/ت۶۴۶۹۷هـ مورخ ۱۴۰۴/۰۹/۱۸؛ ابلاغیه شماره ۱۷۲۸۳ مورخ ۱۴۰۴/۰۹/۱۶",
            "url": "https://sarhaditax.com/changes-tax-rates-1405/",
            "published_on": date(2025, 12, 9),
            "effective_from": date(2026, 3, 21),
            "is_primary": False,
            "position": 2,
            "notes": "بازنشر ثانویه از مصوبه و ابلاغیه؛ حدنصاب ۴۰۰ میلیون ریال برای سال مالی اشخاص حقوقی که از ۱۴۰۵/۰۱/۰۱ آغاز می‌شود اعلام شده است. نسخه رسمی تصویب‌نامه و ابلاغیه باید پیش از تأیید نهایی از روزنامه رسمی/سازمان مالیاتی دریافت شود.",
        },
    )

    question = Question.objects.filter(content=content, position=1).first()
    if question:
        rationales = dict(question.rationales or {})
        rationales["B"] = (
            "نادرست است؛ تبصره ۱ ماده ۱۴۷ درباره تعریف اشخاص مشمول مقررات فصل است. "
            "حکم پذیرش سایر هزینه‌های مربوط به تحصیل درآمد با پیشنهاد سازمان و تصویب وزیر اقتصاد در تبصره ۱ ماده ۱۴۸ آمده است. "
            "ضمن آنکه شرایط ماده ۱۴۷، تعلق به دوره مالی و رعایت نصاب‌ها همچنان باید احراز شود."
        )
        question.rationales = rationales
        question.save(update_fields=["rationales", "updated_at"])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0049_clarify_production_machinery_scope"),
    ]

    operations = [
        migrations.RunPython(
            correct_article_147_and_threshold,
            migrations.RunPython.noop,
        ),
    ]

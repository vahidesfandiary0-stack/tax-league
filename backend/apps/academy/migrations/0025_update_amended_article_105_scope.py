from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def update_amended_article_105_scope(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    replacements = (
        (
            "### ۲. شخص حقوقی غیرانتفاعی هم ممکن است بابت فعالیت انتفاعی مالیات بدهد",
            "### ۲. شخص حقوقیِ تأسیس‌نشده برای تقسیم سود نیز ممکن است بابت فعالیت انتفاعی مالیات بدهد",
        ),
        (
            "اشخاص حقوقی ایرانی غیرتجاری را که به قصد تقسیم سود تأسیس نشده‌اند",
            "اشخاص حقوقی ایرانی را که به قصد تقسیم سود تأسیس نشده‌اند",
        ),
        (
            "بنابراین عنوان «غیرانتفاعی» به‌تنهایی همه درآمدها و فعالیت‌ها را از مالیات خارج نمی‌کند؛ ماهیت فعالیت و احکام معافیت باید بررسی شود.",
            "بنابراین معیار متن اصلاح‌شده، صرفاً عنوان «غیرتجاری» نیست؛ باید احراز شود شخص حقوقی به‌منظور تقسیم سود تأسیس نشده و فعالیت مورد بررسی ماهیت انتفاعی دارد یا خیر. معافیت‌های خاص نیز جداگانه بررسی می‌شوند.",
        ),
    )
    for old, new in replacements:
        body = body.replace(old, new)

    amendment_section = (
        "\n\n### ۷. اصلاح تبصره ۱ ماده ۱۰۵ در قانون مالیات بر سوداگری و سفته‌بازی\n\n"
        "به موجب ماده ۲۰ قانون مالیات بر سوداگری و سفته‌بازی مصوب ۱۴۰۴/۰۴/۰۸، عبارت «غیرتجاری» از تبصره ۱ ماده ۱۰۵ حذف شده است. "
        "بنابراین در تحلیل متن اصلاح‌شده، نباید غیرتجاری بودن شخصیت حقوقی را شرط مستقل شمول دانست؛ "
        "باید متن جاری تبصره، یعنی تأسیس‌نشدن شخص حقوقی ایرانی به‌منظور تقسیم سود و وجود فعالیت انتفاعی، "
        "به‌همراه درآمد مشمول مالیات همان فعالیت و معافیت‌های قابل اعمال بررسی شود. "
        "در پرونده‌های مربوط به سال‌های عملکرد مختلف، نسخه قانون لازم‌الاجرا در همان دوره باید احراز شود.\n\n"
        "**وضعیت حقوقی این اصلاح:** متن اصلاحیه در منبع حقوقی ثانویه قابل مشاهده است؛ "
        "تطبیق نهایی با نسخه منتشرشده در روزنامه رسمی و بررسی آثار زمانی اصلاحیه پیش از تأیید درس الزامی است."
    )
    marker = "### ۷. اصلاح تبصره ۱ ماده ۱۰۵ در قانون مالیات بر سوداگری و سفته‌بازی"
    if marker not in body:
        body = body.rstrip() + amendment_section

    content.body = body
    content.confidence = "medium"
    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "body", "confidence", "review_status", "is_active",
        "reviewer", "reviewed_at", "updated_at",
    ])

    question = Question.objects.filter(content=content, position=2).first()
    if question is not None:
        question.prompt = (
            "یک شخص حقوقی ایرانی به‌منظور تقسیم سود تأسیس نشده است؛ با این حال، "
            "بخشی از فعالیت آن ارائه خدمات در برابر عوض و تحصیل درآمد انتفاعی است. "
            "مدیر مؤسسه ادعا می‌کند چون شخصیت حقوقی برای تقسیم سود ایجاد نشده، "
            "هیچ‌یک از درآمدهای آن مشمول مالیات بر درآمد اشخاص حقوقی نیست. "
            "با لحاظ اصلاح تبصره ۱ ماده ۱۰۵ در سال ۱۴۰۴، کدام تحلیل دقیق‌تر است؟"
        )
        question.options = [
            {"key": "A", "text": "ادعا صحیح است؛ تأسیس‌نشدن برای تقسیم سود، تمام درآمدها و فعالیت‌ها را بدون توجه به ماهیت آنها از مالیات خارج می‌کند."},
            {"key": "B", "text": "درآمد مشمول مالیات فعالیت انتفاعی شخص حقوقی می‌تواند مشمول نرخ ماده ۱۰۵ باشد؛ حذف واژه «غیرتجاری» نیز مانع آن است که نوع غیرتجاری شخصیت حقوقی شرط مستقل تحلیل تلقی شود."},
            {"key": "C", "text": "تمام وجوه دریافتی شخص حقوقی، حتی کمک‌های بلاعوض و درآمدهای معاف، بدون کسر هیچ هزینه‌ای با نرخ ۲۵ درصد مشمول مالیات است."},
            {"key": "D", "text": "فقط در صورت تقسیم واقعی سود بین اعضا مالیات تعلق می‌گیرد و فعالیت انتفاعی بدون تقسیم سود مشمول تبصره ۱ ماده ۱۰۵ نیست."},
        ]
        question.correct_option_key = "B"
        question.rationales = {
            "A": "نادرست است؛ تأسیس‌نشدن برای تقسیم سود، به‌تنهایی همه فعالیت‌ها و درآمدها را معاف نمی‌کند.",
            "B": "درست است؛ تبصره ۱ ماده ۱۰۵ فعالیت انتفاعی شخص حقوقی ایرانیِ تأسیس‌نشده برای تقسیم سود را در محدوده درآمد مشمول مالیات آن فعالیت دربرمی‌گیرد؛ واژه «غیرتجاری» نیز در اصلاحیه ۱۴۰۴ حذف شده است.",
            "C": "نادرست است؛ نرخ بر درآمد مشمول مالیات اعمال می‌شود، نه بر تمام وجوه دریافتی بدون تفکیک و کسرهای قانونی.",
            "D": "نادرست است؛ معیار تبصره، فعالیت انتفاعی است و تقسیم بالفعل سود شرط مقرر برای شمول نیست.",
        }
        question.explanation = (
            "دو موضوع را جدا کنید: هدف تأسیس شخص حقوقی و ماهیت فعالیت درآمدزا. "
            "در متن اصلاح‌شده تبصره ۱ ماده ۱۰۵، واژه «غیرتجاری» حذف شده و درآمد مشمول مالیات فعالیت انتفاعی "
            "شخص حقوقیِ تأسیس‌نشده برای تقسیم سود باید طبق قواعد ماده بررسی شود."
        )
        question.trap_type = "amended_article_105_nonprofit_entity_scope"
        question.difficulty = "advanced"
        question.is_active = False
        question.save(update_fields=[
            "prompt", "options", "correct_option_key", "rationales",
            "explanation", "trap_type", "difficulty", "is_active", "updated_at",
        ])

    Source.objects.get_or_create(
        content=content,
        title="قانون مالیات بر سوداگری و سفته‌بازی؛ ماده ۲۰",
        defaults={
            "source_type": "law",
            "citation": "ماده ۲۰؛ حذف عبارت «غیرتجاری» از تبصره ۱ ماده ۱۰۵ و الحاق تبصره‌های ۸ تا ۱۴",
            "url": "https://hoghogh.ai/laws/قانون-مالیات-بر-سوداگری-و-سفته-بازی/20",
            "published_on": None,
            "effective_from": None,
            "is_primary": False,
            "position": 4,
            "notes": "نسخه قابل مشاهده در پایگاه حقوقی ثانویه است؛ شماره و متن باید با نسخه روزنامه رسمی تطبیق داده شود. تاریخ انتشار را نباید خودکار تاریخ لازم‌الاجرا شدن تلقی کرد.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0024_add_article22_partial_usage_scope_trap"),
    ]

    operations = [
        migrations.RunPython(
            update_amended_article_105_scope,
            migrations.RunPython.noop,
        ),
    ]

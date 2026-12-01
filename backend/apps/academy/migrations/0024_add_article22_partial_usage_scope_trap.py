from django.db import migrations


CONTENT_SLUG = "taxpayer-system-electronic-invoices-and-deductible-costs"


def add_partial_usage_scope_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question, created = Question.objects.get_or_create(
        content=content,
        position=4,
        defaults={
            "prompt": (
                "شرکت «پ» در تمام سال مشمول، برای ۶۰ درصد فروش خود صورتحساب الکترونیکی صادر و ثبت کرده "
                "و ۲۰ درصد دیگر را از طریق کارتخوان بانکیِ مورد استفاده به‌عنوان پایانه فروشگاهی انجام داده است. "
                "۲۰ درصد باقی‌مانده فروش، به مبلغ ۳۰۰ میلیون ریال، بدون صدور صورتحساب الکترونیکی انجام شده است. "
                "با فرض شمول تکالیف در تمام سال و نبود عامل کاهنده یا معافیت خاص، اثر بخشنامه ۲۰۰/۱۴۰۵/۳۲ "
                "و بندهای (الف) و (ب) ماده ۲۲ چیست؟"
            ),
            "options": [
                {"key": "A", "text": "چون بخشی از فروش از مسیر سامانه یا کارتخوان انجام شده، هم جریمه بند (ب) و هم جریمه بند (الف) منتفی است."},
                {"key": "B", "text": "بخشنامه، جریمه بند (ب) را در فرض استفاده جزئی از مسیرهای مقرر منتفی می‌کند؛ اما عدم صدور صورتحساب برای فروش ۳۰۰ میلیون ریالی می‌تواند جداگانه مشمول بند (الف) با جریمه ۳۰ میلیون ریال باشد."},
                {"key": "C", "text": "جریمه بند (ب) بر کل فروش سال و جریمه بند (الف) نیز بر کل فروش شرکت، هر دو به‌طور هم‌زمان تعلق می‌گیرند."},
                {"key": "D", "text": "بخشنامه فقط در صورت استفاده از سامانه مؤدیان اثر دارد و استفاده از کارتخوان بانکی در حکم استفاده از پایانه فروشگاهی نیست."},
            ],
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ بخشنامه ۲۰۰/۱۴۰۵/۳۲ ناظر به نحوه اعمال بند (ب) است و حکم مستقل بند (الف) درباره عدم صدور صورتحساب الکترونیکی را حذف نمی‌کند.",
                "B": "درست است؛ استفاده از سامانه برای بخشی از فروش یا انجام بخشی از فروش از طریق کارتخوان/درگاه مورد استفاده به‌عنوان پایانه فروشگاهی، طبق تبصره اصلاحی مانع اعمال بند (ب) بابت عدم استفاده از پایانه یا حافظه می‌شود. اما فروش فاقد صورتحساب همچنان جداگانه در قلمرو بند (الف) است؛ ۱۰ درصد ۳۰۰ میلیون ریال برابر ۳۰ میلیون ریال و بیشتر از حد ثابت ۲۰ میلیون ریال است.",
                "C": "نادرست است؛ با تحقق شرط استفاده جزئی، بند (ب) بابت عدم استفاده از پایانه یا حافظه اعمال نمی‌شود؛ همچنین جریمه بند (الف) بر فروش فاقد صورتحساب محاسبه می‌شود، نه کل فروش.",
                "D": "نادرست است؛ متن تبصره اصلاحی صریحاً کارتخوان بانکی یا درگاه پرداخت الکترونیکی مورد استفاده به‌عنوان پایانه فروشگاهی را نیز در بر می‌گیرد.",
            },
            "explanation": (
                "ابتدا قلمرو هر تخلف را جدا کنید: بند (ب) درباره عدم استفاده از پایانه/حافظه و بند (الف) درباره عدم صدور صورتحساب الکترونیکی است. "
                "بخشنامه ۲۰۰/۱۴۰۵/۳۲ شرط استفاده جزئی را برای عدم اعمال بند (ب) مقرر کرده، نه اینکه فروش فاقد صورتحساب را از بند (الف) معاف کند. "
                "جریمه بند (الف) در فرض سؤال: ۳۰۰٬۰۰۰٬۰۰۰ × ۱۰٪ = ۳۰٬۰۰۰٬۰۰۰ ریال."
            ),
            "trap_type": "article22_clause_a_vs_b_partial_usage_safe_harbor",
            "difficulty": "advanced",
            "is_active": False,
        },
    )

    if created:
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.save(update_fields=[
            "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0023_add_inheritance_tax_rate_calculation"),
    ]

    operations = [
        migrations.RunPython(
            add_partial_usage_scope_question,
            migrations.RunPython.noop,
        ),
    ]

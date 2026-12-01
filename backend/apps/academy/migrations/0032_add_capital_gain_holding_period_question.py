from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def add_capital_gain_holding_period_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question, created = Question.objects.get_or_create(
        content=content,
        position=5,
        defaults={
            "prompt": (
                "شرکت «پ» یک دارایی غیرمنقول مشمول بند (۱) ماده ۴۶ را پس از استقرار بستر اجرایی ماده ۱۶ مکرر "
                "به بهای ۵ میلیارد ریال تحصیل کرده و ۱۸ ماه بعد به بهای ۷ میلیارد ریال منتقل می‌کند. "
                "فرض کنید ارزش تعدیل‌شده قیمت خرید طبق ضابطه تبصره ۱۰ ماده ۱۰۵، ۶٫۲ میلیارد ریال است "
                "و شرکت قبلاً در همین دوره پنج‌ساله از استثنای یک دارایی در جمله پایانی تبصره ۱۱ استفاده کرده است؛ بنابراین این انتقال مشمول آن استثنا نیست. در تعیین عایدی سرمایه، کدام محاسبه با تبصره‌های ۱۰ و ۱۱ سازگار است؟"
            ),
            "options": [
                {"key": "A", "text": "۸۰۰ میلیون ریال؛ زیرا عایدی تورمی ۱٫۲ میلیارد ریالی در همه دوره‌های تملک از عایدی کل کسر می‌شود."},
                {"key": "B", "text": "۲ میلیارد ریال؛ زیرا با دوره تملک ۱۸ ماهه و با توجه به اینکه استثنای یک دارایی در دوره پنج‌ساله قبلاً مصرف شده، حکم کسر عایدی تورمی تبصره ۱۰ طبق تبصره ۱۱ اعمال نمی‌شود."},
                {"key": "C", "text": "۱٫۲ میلیارد ریال؛ زیرا فقط عایدی تورمی مشمول مالیات است و عایدی واقعی از مأخذ خارج می‌شود."},
                {"key": "D", "text": "صفر؛ زیرا اگر قیمت خرید از ارزش تعدیل‌شده کمتر باشد، کل انتقال زیان تلقی می‌شود."},
            ],
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ این محاسبه عایدی تورمی را کسر می‌کند، اما تبصره ۱۱ مقرر می‌کند در دوره تملک دو سال یا کمتر، حکم تبصره ۱۰ درباره کسر عایدی تورمی لحاظ نشود.",
                "B": "درست است؛ دوره تملک ۱۸ ماه است و از دو سال بیشتر نیست؛ بنابراین عایدی سرمایه قبل از کسر تورم برابر ۷ منهای ۵، یعنی ۲ میلیارد ریال است.",
                "C": "نادرست است؛ عایدی تورمی مبلغی است که در شرایط تبصره ۱۰ از عایدی کل کسر می‌شود، نه اینکه به‌تنهایی مأخذ مالیات باشد.",
                "D": "نادرست است؛ ارزش تعدیل‌شده ۶٫۲ میلیارد ریال از قیمت خرید ۵ میلیارد ریال بیشتر است و به معنای زیان انتقال نیست؛ افزون بر آن، دوره تملک کوتاه‌تر از دو سال است.",
            },
            "explanation": (
                "ابتدا دوره تملک و استثنای یک دارایی در هر پنج سال را بررسی کنید. چون ۱۸ ماه کمتر از دو سال است و شرکت قبلاً استثنای مزبور را برای دارایی دیگری مصرف کرده، تبصره ۱۱ مانع اعمال تعدیل تورمی موضوع تبصره ۱۰ می‌شود. "
                "در نتیجه، با فرض‌های سؤال، عایدی قابل محاسبه پیش از سایر احکام و معافیت‌ها برابر ۷ − ۵ = ۲ میلیارد ریال است. "
                "عدد ۸۰۰ میلیون ریال فقط در فرضی به دست می‌آید که کسر عایدی تورمی مجاز باشد."
            ),
            "trap_type": "capital_gain_inflation_adjustment_holding_period",
            "difficulty": "advanced",
            "is_active": False,
        },
    )

    if created:
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.confidence = "medium"
        content.save(update_fields=[
            "review_status", "is_active", "reviewer", "reviewed_at",
            "confidence", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0031_merge_academy_calculation_and_vat_branches"),
    ]

    operations = [
        migrations.RunPython(
            add_capital_gain_holding_period_question,
            migrations.RunPython.noop,
        ),
    ]

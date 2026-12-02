from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def clarify_capital_gain_activity_link(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=5).first()
    if question is None:
        return

    question.prompt = (
        "شرکت «پ» یک ملکِ مشمول بند (۱) ماده ۴۶ را که صریحاً مرتبط با فعالیت اقتصادی شرکت است، "
        "پس از استقرار بستر اجرایی ماده ۱۶ مکرر به بهای ۵ میلیارد ریال تحصیل کرده و ۱۸ ماه بعد "
        "به بهای ۷ میلیارد ریال منتقل می‌کند. فرض کنید ارزش تعدیل‌شده قیمت خرید طبق ضابطه تبصره ۱۰ "
        "ماده ۱۰۵، ۶٫۲ میلیارد ریال است و شرکت قبلاً در همین دوره پنج‌ساله از استثنای یک دارایی "
        "در جمله پایانی تبصره ۱۱ استفاده کرده است؛ بنابراین این انتقال مشمول آن استثنا نیست. "
        "با فرض ارتباط ملک با فعالیت شرکت و نبود حکم خاص دیگر، در تعیین عایدی سرمایه کدام محاسبه "
        "با تبصره‌های ۱۰، ۱۱ و ۱۳ سازگار است؟"
    )
    rationales = dict(question.rationales or {})
    rationales["B"] = (
        "درست است؛ علاوه بر اینکه دوره تملک ۱۸ ماه و کمتر از دو سال است و استثنای یک دارایی "
        "در دوره پنج‌ساله قبلاً مصرف شده، سؤال تصریح می‌کند ملک با فعالیت شرکت مرتبط است؛ "
        "بنابراین مانع تبصره ۱۳ درباره دارایی نامرتبط مطرح نیست. در نتیجه تبصره ۱۱ مانع اعمال "
        "تعدیل تورمی تبصره ۱۰ می‌شود و عایدی برابر ۷ منهای ۵، یعنی ۲ میلیارد ریال است."
    )
    rationales["A"] = (
        "نادرست است؛ این گزینه عایدی تورمی ۱٫۲ میلیارد ریالی را کسر می‌کند، در حالی که با دوره "
        "تملک ۱۸ ماهه، مصرف قبلی استثنای یک دارایی و ارتباط دارایی با فعالیت شرکت، حکم تبصره ۱۱ "
        "مانع اعمال تعدیل تورمی تبصره ۱۰ است."
    )
    question.rationales = rationales
    question.explanation = (
        "ابتدا ارتباط دارایی با فعالیت شرکت را بررسی کنید: چون سؤال این ارتباط را صریحاً برقرار "
        "می‌داند، حکم تبصره ۱۳ درباره دارایی نامرتبط مانع اعمال تبصره ۱۰ نیست. سپس دوره تملک و "
        "استثنای یک دارایی در هر پنج سال را بسنجید. چون دوره ۱۸ ماه است و استثنا قبلاً مصرف شده، "
        "تبصره ۱۱ مانع کسر عایدی تورمی می‌شود؛ پس با فرض‌های سؤال، عایدی برابر ۷ − ۵ = ۲ میلیارد "
        "ریال است."
    )
    question.is_active = False
    question.save(update_fields=[
        "prompt", "rationales", "explanation", "is_active", "updated_at",
    ])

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
        ("academy", "0044_correct_taxpayer_expense_rule_effective_date"),
    ]

    operations = [
        migrations.RunPython(
            clarify_capital_gain_activity_link,
            migrations.RunPython.noop,
        ),
    ]

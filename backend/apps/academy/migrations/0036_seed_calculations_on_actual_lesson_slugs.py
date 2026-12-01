from django.db import migrations


DEPRECIATION_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"
INHERITANCE_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"


def ensure_draft_question(Content, Question, slug, position, values):
    content = Content.objects.filter(slug=slug).first()
    if content is None:
        return

    Question.objects.get_or_create(
        content=content,
        position=position,
        defaults=values,
    )
    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
    ])


def add_missing_calculation_questions(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    ensure_draft_question(
        Content,
        Question,
        DEPRECIATION_SLUG,
        4,
        {
            "prompt": (
                "شرکت «الف» ماشینی را به بهای تاریخی ۱۰ میلیارد ریال خریداری کرده است. "
                "تا تاریخ فروش، استهلاک قابل قبول مالیاتی آن طبق جدول و مقررات لازم‌الاجرا ۶ میلیارد ریال است. "
                "شرکت در دفاتر، ماشین را ۳ میلیارد ریال تجدید ارزیابی کرده و ارزش دفتری شامل این افزایش را ثبت کرده است. "
                "ماشین به بهای ۳٫۲ میلیارد ریال فروخته می‌شود. با فرض تحقق سایر شرایط تبصره ۲ ماده ۱۴۹، "
                "زیان قابل قبول مالیاتی فروش چقدر است؟"
            ),
            "options": [
                {"key": "A", "text": "۳٫۸ میلیارد ریال؛ زیرا ارزش دفتری پس از تجدید ارزیابی، یعنی ۷ میلیارد ریال، مبنای کسر بهای فروش است."},
                {"key": "B", "text": "۰٫۸ میلیارد ریال؛ زیرا ارزش مستهلک‌نشده بدون اعمال تجدید ارزیابی، یعنی ۴ میلیارد ریال، با بهای فروش مقایسه می‌شود."},
                {"key": "C", "text": "۶٫۸ میلیارد ریال؛ زیرا بهای تاریخی ۱۰ میلیارد ریال پس از کسر بهای فروش، تماماً زیان قابل قبول است."},
                {"key": "D", "text": "۳ میلیارد ریال؛ زیرا افزایش ناشی از تجدید ارزیابی باید از ارزش دفتری کسر شود و سپس بهای فروش نادیده گرفته شود."},
            ],
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ تبصره ۲ برای دارایی تجدید ارزیابی‌شده، ارزش دفتری بدون اعمال تجدید ارزیابی را مبنا قرار می‌دهد؛ افزایش ۳ میلیارد ریالی وارد محاسبه نمی‌شود.",
                "B": "درست است؛ ارزش مستهلک‌نشده مالیاتی برابر ۱۰ منهای ۶، یعنی ۴ میلیارد ریال است. با کسر بهای فروش ۳٫۲ میلیارد ریالی، زیان قابل بررسی ۰٫۸ میلیارد ریال خواهد بود.",
                "C": "نادرست است؛ بهای تاریخی ناخالص مبنا نیست؛ استهلاک قابل قبول مالیاتی باید از آن کسر شود.",
                "D": "نادرست است؛ پس از حذف اثر تجدید ارزیابی، حاصل فروش همچنان باید از ارزش مستهلک‌نشده کسر شود.",
            },
            "explanation": "ابتدا اثر تجدید ارزیابی را از مبنا کنار بگذارید؛ سپس ارزش مستهلک‌نشده را از بهای تاریخی پس از کسر استهلاک مالیاتی به دست آورید: ۱۰ − ۶ − ۳٫۲ = ۰٫۸ میلیارد ریال.",
            "trap_type": "tax_undepreciated_value_after_revaluation",
            "difficulty": "advanced",
            "is_active": False,
        },
    )

    ensure_draft_question(
        Content,
        Question,
        INHERITANCE_SLUG,
        4,
        {
            "prompt": (
                "متوفی پس از لازم‌الاجرا شدن اصلاحیه ۱۳۹۴/۰۴/۳۱ قانون مالیات‌های مستقیم فوت کرده و تنها وراث او "
                "یک برادر و یک خواهر هستند. ماترک مورد سؤال فقط شامل سپرده بانکی به ارزش ۲٫۴ میلیارد ریال "
                "و خودروی سواری به ارزش مبنای مالیاتی ۱٫۵ میلیارد ریال است. با فرض نبود معافیت یا حکم خاص، "
                "مالیات این دو قلم با اعمال مواد ۱۷ و ۱۸ و ضریب طبقه وراث چقدر است؟"
            ),
            "options": [
                {"key": "A", "text": "۱۰۲ میلیون ریال؛ زیرا نرخ‌های پایه ماده ۱۷ بدون تغییر برای تمام طبقات وراث اعمال می‌شود."},
                {"key": "B", "text": "۲۰۴ میلیون ریال؛ زیرا سپرده با نرخ پایه ۳ درصد و خودرو با نرخ پایه ۲ درصد محاسبه و سپس نرخ هر دو برای طبقه دوم دو برابر می‌شود."},
                {"key": "C", "text": "۱۸۶ میلیون ریال؛ زیرا نرخ پایه ۲ درصد برای سپرده و ۳ درصد برای خودرو اعمال و سپس هر دو دو برابر می‌شود."},
                {"key": "D", "text": "۳۹۰ میلیون ریال؛ زیرا تمام دارایی‌های طبقه دوم بدون تفکیک نوع مال با نرخ ۱۰ درصد محاسبه می‌شوند."},
            ],
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ ۱۰۲ میلیون ریال حاصل اعمال نرخ‌های پایه طبقه اول است و ضریب دوبرابری طبقه دوم را نادیده می‌گیرد.",
                "B": "درست است؛ سپرده: ۲٫۴ میلیارد × ۳٪ × ۲ = ۱۴۴ میلیون ریال؛ خودرو: ۱٫۵ میلیارد × ۲٪ × ۲ = ۶۰ میلیون ریال؛ جمع ۲۰۴ میلیون ریال است.",
                "C": "نادرست است؛ نرخ پایه سپرده بانکی و خودرو جابه‌جا شده است.",
                "D": "نادرست است؛ نرخ ۱۰ درصد بند ۳ به سپرده و خودرو که در بندهای خاص ماده ۱۷ نرخ جداگانه دارند، تسری نمی‌یابد.",
            },
            "explanation": "ابتدا هر قلم را در بند درست ماده ۱۷ طبقه‌بندی کنید؛ سپس نرخ پایه و ضریب طبقه دوم را اعمال کنید. سپرده ۱۴۴ و خودرو ۶۰ میلیون ریال مالیات دارد؛ جمع ۲۰۴ میلیون ریال است.",
            "trap_type": "inheritance_asset_rate_and_heir_class_multiplier",
            "difficulty": "advanced",
            "is_active": False,
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0035_correct_agricultural_ruling_number_mapping"),
    ]

    operations = [
        migrations.RunPython(
            add_missing_calculation_questions,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


DEPRECIATION_SLUG = "direct-tax-depreciation-revaluation-disposal-loss"
INHERITANCE_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"


def add_question(apps, content, position, values):
    Question = apps.get_model("academy", "AcademyQuizQuestion")
    question, created = Question.objects.get_or_create(
        content=content,
        position=position,
        defaults={
            "prompt": values["prompt"],
            "options": values["options"],
            "correct_option_key": values["correct"],
            "rationales": values["rationales"],
            "explanation": values["explanation"],
            "trap_type": values["trap_type"],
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


def seed_missing_calculation_questions(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")

    depreciation = Content.objects.filter(slug=DEPRECIATION_SLUG).first()
    if depreciation:
        add_question(
            apps,
            depreciation,
            4,
            {
                "prompt": (
                    "شرکت «الف» ماشینی را به بهای تاریخی ۱۰ میلیارد ریال خریداری کرده است. "
                    "تا تاریخ فروش، استهلاک قابل قبول مالیاتی آن طبق مقررات ۶ میلیارد ریال است. "
                    "شرکت در دفاتر مالی، ماشین را ۳ میلیارد ریال تجدید ارزیابی کرده و ارزش دفتری فعلی را "
                    "با احتساب این افزایش ثبت کرده است. ماشین به بهای ۳٫۲ میلیارد ریال فروخته می‌شود. "
                    "با فرض تحقق سایر شرایط تبصره ۲ ماده ۱۴۹، زیان قابل قبول مالیاتی فروش چقدر است؟"
                ),
                "options": [
                    {"key": "A", "text": "۳٫۸ میلیارد ریال؛ زیرا ارزش دفتری پس از تجدید ارزیابی، یعنی ۷ میلیارد ریال، مبنای کسر بهای فروش است."},
                    {"key": "B", "text": "۰٫۸ میلیارد ریال؛ زیرا ارزش مستهلک‌نشده بدون اعمال تجدید ارزیابی، یعنی ۴ میلیارد ریال، با بهای فروش مقایسه می‌شود."},
                    {"key": "C", "text": "۶٫۸ میلیارد ریال؛ زیرا بهای تاریخی ۱۰ میلیارد ریال پس از کسر بهای فروش، تماماً زیان قابل قبول است."},
                    {"key": "D", "text": "۳ میلیارد ریال؛ زیرا افزایش ناشی از تجدید ارزیابی باید از ارزش دفتری کسر شود و سپس بهای فروش نادیده گرفته شود."},
                ],
                "correct": "B",
                "rationales": {
                    "A": "نادرست است؛ تبصره ۲ برای دارایی تجدید ارزیابی‌شده، ارزش دفتری بدون اعمال تجدید ارزیابی را مبنا قرار می‌دهد؛ افزایش ۳ میلیارد ریالی وارد محاسبه نمی‌شود.",
                    "B": "درست است؛ ارزش مستهلک‌نشده مالیاتی برابر ۱۰ منهای ۶، یعنی ۴ میلیارد ریال است. با کسر بهای فروش ۳٫۲ میلیارد ریالی، زیان قابل بررسی ۰٫۸ میلیارد ریال خواهد بود.",
                    "C": "نادرست است؛ بهای تاریخی ناخالص مبنا نیست؛ استهلاک قابل قبول مالیاتی باید از آن کسر شود تا ارزش مستهلک‌نشده به دست آید.",
                    "D": "نادرست است؛ پس از حذف اثر تجدید ارزیابی، حاصل فروش همچنان باید از ارزش مستهلک‌نشده کسر شود؛ مبلغ افزایش تجدید ارزیابی به‌تنهایی زیان نیست.",
                },
                "explanation": "ابتدا اثر تجدید ارزیابی را از مبنا کنار بگذارید؛ سپس ارزش مستهلک‌نشده را از بهای تاریخی پس از کسر استهلاک قابل قبول مالیاتی به دست آورید. در پایان، بهای فروش را از آن کم کنید: ۱۰ − ۶ − ۳٫۲ = ۰٫۸ میلیارد ریال.",
                "trap_type": "tax_undepreciated_value_after_revaluation",
            },
        )

    inheritance = Content.objects.filter(slug=INHERITANCE_SLUG).first()
    if inheritance:
        add_question(
            apps,
            inheritance,
            4,
            {
                "prompt": (
                    "متوفی پس از لازم‌الاجرا شدن مقررات فعلی فوت کرده و تنها وراث او برادر و خواهر هستند. "
                    "پس از احراز مبانی ارزش‌گذاری ماده ۱۷، ماترکِ مورد سؤال فقط شامل سپرده بانکی به ارزش ۲٫۴ میلیارد ریال "
                    "و خودروی سواری به ارزش مبنای مالیاتی ۱٫۵ میلیارد ریال است. با فرض نبود معافیت یا حکم خاص، "
                    "مالیات این دو قلم با اعمال مواد ۱۷ و ۱۸ و ضریب طبقه وراث چقدر است؟"
                ),
                "options": [
                    {"key": "A", "text": "۱۰۲ میلیون ریال؛ زیرا نرخ‌های پایه ماده ۱۷ بدون تغییر برای تمام طبقات وراث اعمال می‌شود."},
                    {"key": "B", "text": "۲۰۴ میلیون ریال؛ زیرا سپرده با نرخ پایه ۳ درصد و خودرو با نرخ پایه ۲ درصد محاسبه و سپس نرخ هر دو برای طبقه دوم دو برابر می‌شود."},
                    {"key": "C", "text": "۱۸۶ میلیون ریال؛ زیرا نرخ پایه ۲ درصد برای سپرده و ۳ درصد برای خودرو اعمال و سپس هر دو دو برابر می‌شود."},
                    {"key": "D", "text": "۳۹۰ میلیون ریال؛ زیرا تمام دارایی‌های طبقه دوم بدون تفکیک نوع مال با نرخ ۱۰ درصد محاسبه می‌شوند."},
                ],
                "correct": "B",
                "rationales": {
                    "A": "نادرست است؛ ۱۰۲ میلیون ریال حاصل اعمال نرخ‌های پایه طبقه اول است و ضریب دوبرابری طبقه دوم را نادیده می‌گیرد.",
                    "B": "درست است؛ سپرده: ۲٫۴ میلیارد × ۳٪ × ۲ = ۱۴۴ میلیون ریال؛ خودرو: ۱٫۵ میلیارد × ۲٪ × ۲ = ۶۰ میلیون ریال؛ جمع مالیات دو قلم ۲۰۴ میلیون ریال است.",
                    "C": "نادرست است؛ نرخ پایه سپرده بانکی و خودرو جابه‌جا شده است؛ طبقه‌بندی هر دارایی باید بر اساس بند مربوط ماده ۱۷ انجام شود.",
                    "D": "نادرست است؛ نرخ ۱۰ درصد را نمی‌توان به سپرده و خودرو که در بندهای خاص ماده ۱۷ نرخ جداگانه دارند، تسری داد.",
                },
                "explanation": "ابتدا هر قلم را در بند درست ماده ۱۷ طبقه‌بندی کنید؛ سپس نرخ پایه طبقه اول را اعمال و در پایان ضریب طبقه دوم را لحاظ کنید. سپرده ۱۴۴ میلیون ریال و خودرو ۶۰ میلیون ریال مالیات دارد؛ جمع برابر ۲۰۴ میلیون ریال است.",
                "trap_type": "inheritance_asset_rate_and_heir_class_multiplier",
            },
        )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0027_strengthen_agricultural_case_question"),
    ]

    operations = [
        migrations.RunPython(
            seed_missing_calculation_questions,
            migrations.RunPython.noop,
        ),
    ]

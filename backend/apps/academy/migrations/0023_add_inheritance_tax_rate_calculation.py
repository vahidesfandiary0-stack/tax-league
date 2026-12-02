from django.db import migrations


CONTENT_SLUG = "inheritance-tax-heir-classes-asset-categories-and-debts"


def add_heir_multiplier_calculation(apps, schema_editor):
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
            "correct_option_key": "B",
            "rationales": {
                "A": "نادرست است؛ ۱۰۲ میلیون ریال حاصل اعمال نرخ‌های پایه طبقه اول است و ضریب دوبرابری طبقه دوم را نادیده می‌گیرد.",
                "B": "درست است؛ سپرده: ۲٫۴ میلیارد × ۳٪ × ۲ = ۱۴۴ میلیون ریال؛ خودرو: ۱٫۵ میلیارد × ۲٪ × ۲ = ۶۰ میلیون ریال؛ جمع مالیات دو قلم ۲۰۴ میلیون ریال است.",
                "C": "نادرست است؛ نرخ پایه سپرده بانکی و خودرو جابه‌جا شده است؛ طبقه‌بندی هر دارایی باید بر اساس بند مربوط ماده ۱۷ انجام شود.",
                "D": "نادرست است؛ نرخ ۱۰ درصد را نمی‌توان به سپرده و خودرو که در بندهای خاص ماده ۱۷ نرخ جداگانه دارند، تسری داد.",
            },
            "explanation": (
                "ابتدا هر قلم را در بند درست ماده ۱۷ طبقه‌بندی کنید؛ سپس نرخ پایه طبقه اول را اعمال و در پایان ضریب طبقه دوم را لحاظ کنید. "
                "سپرده ۱۴۴ میلیون ریال و خودرو ۶۰ میلیون ریال مالیات دارد؛ جمع برابر ۲۰۴ میلیون ریال است."
            ),
            "trap_type": "inheritance_asset_rate_and_heir_class_multiplier",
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
        ("academy", "0022_add_depreciation_sale_loss_calculation"),
    ]

    operations = [
        migrations.RunPython(
            add_heir_multiplier_calculation,
            migrations.RunPython.noop,
        ),
    ]

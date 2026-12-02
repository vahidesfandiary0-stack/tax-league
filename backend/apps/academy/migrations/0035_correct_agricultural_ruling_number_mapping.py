from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"

OLD_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ درباره نمک‌زنی محصولات کشاورزی و دادنامه شماره "
    "۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ درباره طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن، "
    "هیأت عمومی اعلام کرد تبصره ماده ۹ تعریف جامع فرآوری یا فهرست حصری محصولات کشاورزی فرآوری‌نشده نیست. "
    "مقرراتی که این عملیات را به‌طور کلی از شمول معافیت خارج می‌کردند، در حدود موضوع آرای یادشده ابطال شدند."
)

CORRECT_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ درباره طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن "
    "و دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ درباره نمک‌زنی محصولات کشاورزی، "
    "هیأت عمومی اعلام کرد تبصره ماده ۹ تعریف جامع فرآوری یا فهرست حصری محصولات کشاورزی فرآوری‌نشده نیست. "
    "مقرراتی که این عملیات را به‌طور کلی از شمول معافیت خارج می‌کردند، در حدود موضوع آرای یادشده ابطال شدند."
)


def correct_agricultural_ruling_number_mapping(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    if OLD_PARAGRAPH in body:
        body = body.replace(OLD_PARAGRAPH, CORRECT_PARAGRAPH)
    elif CORRECT_PARAGRAPH not in body:
        body = body.rstrip() + (
            "\n\n### اصلاح تطبیق شماره دادنامه‌های هیأت عمومی\n\n"
            + CORRECT_PARAGRAPH
        )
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

    question = Question.objects.filter(content=content, position=4).first()
    if question is None:
        return

    question.rationales = {
        **(question.rationales or {}),
        "B": (
            "درست است؛ شستشو، درجه‌بندی و بسته‌بندی در تبصره ماده ۹ آمده‌اند؛ "
            "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ ناظر به نمک‌زنی است "
            "و دادنامه ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ ناظر به طعم‌دارکردن با افزودنی، "
            "خردکردن و پودرکردن. نتیجه فقط در حدود موضوع و شرایط همان آرا قابل اعمال است."
        ),
    }
    question.explanation = (
        "ابتدا عملیات محصول اول را با فهرست صریح تبصره ماده ۹ تطبیق دهید؛ "
        "سپس نمک‌زنی محصول دوم را با دادنامه ۶۴۲۵ و پودرکردن، خردکردن و طعم‌دارکردن محصول سوم را "
        "با دادنامه ۶۲۱۸ مقایسه کنید. این دو رأی به‌ترتیب مقررات محدودکننده معافیت در موضوع نمک‌زنی "
        "و عملیات یادشده را ابطال کرده‌اند؛ نتیجه را به عملیات متفاوت و بررسی‌نشده تعمیم ندهید."
    )
    question.is_active = False
    question.save(update_fields=[
        "rationales", "explanation", "is_active", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0034_correct_vat_credit_distractor"),
    ]

    operations = [
        migrations.RunPython(
            correct_agricultural_ruling_number_mapping,
            migrations.RunPython.noop,
        ),
    ]

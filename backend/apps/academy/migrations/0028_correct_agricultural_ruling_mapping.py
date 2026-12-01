from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"


OLD_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ درباره نمک‌زنی محصولات کشاورزی و دادنامه شماره "
    "۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ درباره طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن، "
    "هیأت عمومی اعلام کرد تبصره ماده ۹ تعریف جامع فرآوری یا فهرست حصری محصولات کشاورزی فرآوری‌نشده نیست. "
    "مقرراتی که این عملیات را به‌طور کلی از شمول معافیت خارج می‌کردند، در حدود موضوع آرای یادشده ابطال شدند."
)

CORRECT_PARAGRAPH = (
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴، هیأت عمومی بخشنامه ۲۰۰/۱۴۰۳/۱۶ را از آن جهت ابطال کرد "
    "که طعم‌دار کردن با افزودنی، خرد کردن و پودر کردن را به‌صورت حصری از شمول معافیت خارج کرده بود. "
    "در دادنامه شماره ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ نیز بند ۲ نامه شماره ۲۱۲/۱۷۱۱۲/ص درباره خارج دانستن "
    "نمک‌زنی از معافیت ابطال شد. مبنای مشترک دو رأی این است که تبصره ماده ۹ تعریف جامع فرآوری یا فهرست حصری "
    "محصولات کشاورزی فرآوری‌نشده نیست؛ هر رأی باید با موضوع و مقرره مورد رسیدگی خودش تطبیق داده شود."
)


def correct_ruling_mapping(apps, schema_editor):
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
            "\n\n### اصلاح تطبیق شماره دادنامه‌ها با موضوع هر رأی\n\n"
            + CORRECT_PARAGRAPH
        )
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

    question = Question.objects.filter(content=content, position=4).first()
    if question is not None:
        question.prompt = (
            "یک تعاونی باغداری سه محصول عرضه می‌کند: محصول اول فقط شسته، درجه‌بندی و بسته‌بندی شده؛ "
            "محصول دوم پس از برداشت نمک‌زنی شده؛ محصول سوم پودر و خرد شده و با افزودنی طعم‌دار شده است. "
            "فرض کنید عملیات محصول دوم و سوم دقیقاً با موضوع و شرایط مقررات مورد رسیدگی در دو رأی زیر منطبق است: "
            "دادنامه ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ درباره بخشنامه‌ای که طعم‌دارکردن با افزودنی، خردکردن و پودرکردن "
            "را از معافیت خارج کرده بود؛ و دادنامه ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ درباره نامه‌ای که نمک‌زنی "
            "را از معافیت خارج می‌دانست. ممیز هر سه را صرفاً به دلیل انجام عملیات پس از برداشت، فرآوری‌شده تلقی می‌کند. "
            "کدام تحلیل دقیق‌تر است؟"
        )
        question.options = [
            {"key": "A", "text": "هر سه محصول قطعاً مشمول مالیات‌اند؛ زیرا هر عملیات پس از برداشت، بدون استثنا فرآوری محسوب می‌شود."},
            {"key": "B", "text": "محصول اول در زمره عملیات تصریح‌شده در تبصره ماده ۹ است؛ محصول دوم و سوم نیز در حدود موضوع و شرایط مقررات ابطال‌شده در دو رأی یادشده، صرفاً به استناد آن عملیات از معافیت خارج نمی‌شوند."},
            {"key": "C", "text": "هر سه محصول بدون هیچ بررسی دیگری معاف‌اند؛ آرای دیوان تمام عملیات صنعتی و شیمیایی روی محصولات کشاورزی را از شمول مالیات خارج کرده‌اند."},
            {"key": "D", "text": "فقط محصول اول معاف است؛ رأی ۹۵۶۲۱۸ مربوط به نمک‌زنی و رأی ۱۶۱۶۴۲۵ مربوط به پودرکردن و طعم‌دارکردن است."},
        ]
        question.correct_option_key = "B"
        question.rationales = {
            "A": "نادرست است؛ رأی ۹۵۶۲۱۸ و رأی ۱۶۱۶۴۲۵ هر دو مقرراتی را که عملیات مشخص را به‌صورت حصری از معافیت خارج می‌کردند، ابطال کرده‌اند.",
            "B": "درست است؛ رأی ۹۵۶۲۱۸ ناظر به طعم‌دارکردن با افزودنی، خردکردن و پودرکردن در بخشنامه ۲۰۰/۱۴۰۳/۱۶ است؛ رأی ۱۶۱۶۴۲۵ ناظر به نمک‌زنی در بند ۲ نامه ۲۱۲/۱۷۱۱۲/ص است. دامنه هر دو رأی باید در حدود موضوع و مقرره مورد رسیدگی فهمیده شود.",
            "C": "نادرست است؛ آرای یادشده معافیت عام برای هر نوع عملیات صنعتی یا شیمیایی ایجاد نمی‌کنند.",
            "D": "نادرست است؛ موضوع دو دادنامه در این گزینه جابه‌جا شده است.",
        }
        question.explanation = (
            "کلید پاسخ، تطبیق درست شماره دادنامه با مقرره و عملیات مورد رسیدگی است: ۹۵۶۲۱۸ درباره طعم‌دارکردن با افزودنی، "
            "خردکردن و پودرکردن؛ ۱۶۱۶۴۲۵ درباره نمک‌زنی. از این آرا نباید نتیجه‌ای فراتر از موضوع آنها استخراج کرد."
        )
        question.trap_type = "agricultural_processing_case_law_sequence"
        question.difficulty = "advanced"
        question.is_active = False
        question.save(update_fields=[
            "prompt", "options", "correct_option_key", "rationales",
            "explanation", "trap_type", "difficulty", "is_active", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0027_strengthen_agricultural_case_question"),
    ]

    operations = [
        migrations.RunPython(
            correct_ruling_mapping,
            migrations.RunPython.noop,
        ),
    ]

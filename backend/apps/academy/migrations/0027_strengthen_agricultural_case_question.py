from django.db import migrations


CONTENT_SLUG = "vat-unprocessed-agricultural-products-processing-boundary"


def strengthen_agricultural_case_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=4).first()
    if question is None:
        return

    question.prompt = (
        "یک تعاونی باغداری سه محصول عرضه می‌کند: محصول اول فقط شسته، درجه‌بندی و بسته‌بندی شده؛ "
        "محصول دوم پس از برداشت نمک‌زنی شده؛ محصول سوم پودر و خرد شده و با افزودنی طعم‌دار شده است. "
        "فرض کنید عملیات محصول دوم و سوم دقیقاً با موضوع و شرایطی منطبق است که در دادنامه‌های "
        "۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ مورخ ۱۴۰۴/۰۴/۲۴ و ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ مورخ ۱۴۰۴/۰۷/۰۱ بررسی شده‌اند. "
        "ممیز هر سه را صرفاً به دلیل انجام عملیات پس از برداشت، فرآوری‌شده تلقی می‌کند. "
        "با لحاظ ماده ۹ و بخشنامه ۲۰۰/۱۴۰۴/۹۴، کدام تحلیل دقیق‌تر است؟"
    )
    question.options = [
        {"key": "A", "text": "هر سه محصول قطعاً مشمول مالیات‌اند؛ زیرا هر عملیات پس از برداشت، بدون استثنا فرآوری محسوب می‌شود."},
        {"key": "B", "text": "محصول اول طبق تبصره ماده ۹ فرآوری‌نشده است؛ محصول دوم و سوم نیز در حدود موضوع و شرایط آرای یادشده از شمول فرآوری خارج‌اند، اما این نتیجه را نمی‌توان به عملیات متفاوت و بررسی‌نشده تعمیم داد."},
        {"key": "C", "text": "هر سه محصول بدون هیچ بررسی دیگری معاف‌اند؛ آرای دیوان تمام عملیات صنعتی و شیمیایی روی محصولات کشاورزی را از شمول مالیات خارج کرده‌اند."},
        {"key": "D", "text": "فقط محصول اول معاف است؛ بخشنامه ۲۰۰/۱۴۰۴/۹۴ بخشنامه‌های ابطال‌شده قبلی را احیا کرده و پودرکردن، خردکردن و طعم‌دارکردن را فرآوری اعلام کرده است."},
    ]
    question.correct_option_key = "B"
    question.rationales = {
        "A": "نادرست است؛ تبصره ماده ۹ برخی عملیات را صریحاً غیرِفرآوری می‌داند و آرای هیأت عمومی نیز عملیات مشخص دیگری را در حدود موضوع خود بررسی کرده‌اند.",
        "B": "درست است؛ شستشو، درجه‌بندی و بسته‌بندی در تبصره ماده ۹ آمده‌اند؛ رأی ۱۴۰۴۳۱۳۹۰۰۰۰۹۵۶۲۱۸ ناظر به نمک‌زنی و رأی ۱۴۰۴۳۱۳۹۰۰۰۱۶۱۶۴۲۵ ناظر به پودرکردن، خردکردن و طعم‌دارکردن با افزودنی است. نتیجه فقط در حدود موضوع و شرایط همان آرا قابل اعمال است.",
        "C": "نادرست است؛ آرای خاص درباره عملیات مشخص صادر شده‌اند و معافیت عام برای هر تغییر صنعتی یا شیمیایی ایجاد نمی‌کنند.",
        "D": "نادرست است؛ بخشنامه ۲۰۰/۱۴۰۴/۹۴ آرای یادشده را ابلاغ می‌کند و نباید آن را احیای مقررات ابطال‌شده یا وارونه‌کردن مفاد آرا تلقی کرد.",
    }
    question.explanation = (
        "ابتدا عملیات محصول اول را با فهرست صریح تبصره ماده ۹ تطبیق دهید؛ سپس دو عملیات دیگر را با موضوع دقیق "
        "دادنامه‌های ۶۲۱۸ و ۶۴۲۵ مقایسه کنید. بخشنامه ۲۰۰/۱۴۰۴/۹۴ این آرا را ابلاغ کرده است، "
        "اما هیچ‌یک مجوز تعمیم نتیجه به همه عملیات فرآوری متفاوت نیست."
    )
    question.trap_type = "agricultural_processing_case_law_sequence"
    question.difficulty = "advanced"
    question.is_active = False
    question.save(update_fields=[
        "prompt", "options", "correct_option_key", "rationales",
        "explanation", "trap_type", "difficulty", "is_active", "updated_at",
    ])

    content.review_status = "in_review"
    content.is_active = False
    content.reviewer_id = None
    content.reviewed_at = None
    content.save(update_fields=[
        "review_status", "is_active", "reviewer", "reviewed_at", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0026_correct_agricultural_ruling_references"),
    ]

    operations = [
        migrations.RunPython(
            strengthen_agricultural_case_question,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "taxpayer-system-electronic-invoices-and-deductible-costs"


def clarify_article22_penalty_overlap(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    anchor = (
        "این حکم را به عدم صدور صورتحساب الکترونیکی برای بخش دیگر فروش تعمیم ندهید؛ "
        "آن موضوع باید مستقل و با توجه به بند «الف» و استثناهای قانونی بررسی شود."
    )
    addition = (
        "\n\n"
        "در این مرحله، **تبصره ۳ ماده ۲۲** را نیز اعمال کنید: اگر جریمه بند «ب» اعمال شود، "
        "جریمه‌های بندهای «الف» و «ت» اعمال نمی‌شوند. اگر بند «ب» تعلق نگیرد، باید امکان اعمال "
        "بندهای «الف» و «ت» با توجه به شرایط خودشان بررسی شود. پس «بررسی مستقل بند الف» به معنی "
        "جمع خودکار جریمه‌های بندهای الف و ب نیست.\n\n"
        "همچنین مبلغ ثابت ۲۰ میلیون ریال در متن پایه ماده ۲۲ آمده، اما تبصره ۱ همان ماده مقرر کرده "
        "مبالغ ثابت متناسب با نرخ تورم سالانه توسط سازمان اعلام شوند. در محاسبه پرونده واقعی، مبلغ "
        "اعلامی معتبر برای سال وقوع تخلف را کنترل کنید و رقم پایه را بدون بررسی، مبلغ قطعی سال جاری فرض نکنید."
    )
    body = content.body or ""
    if anchor in body and "تبصره ۳ ماده ۲۲**" not in body:
        body = body.replace(anchor, anchor + addition, 1)
        content.body = body
        content.review_status = "in_review"
        content.is_active = False
        content.reviewer_id = None
        content.reviewed_at = None
        content.save(update_fields=[
            "body", "review_status", "is_active", "reviewer",
            "reviewed_at", "updated_at",
        ])

    question = Question.objects.filter(content=content, position=4).first()
    if question is not None:
        question.explanation = (
            "تله سؤال، یکی دانستن عدم استفاده از پایانه/حافظه با عدم صدور صورتحساب است. "
            "به موجب تبصره بخشنامه، بند ب بابت عدم استفاده از پایانه/حافظه اعمال نمی‌شود؛ "
            "پس باید بند الف را جداگانه بررسی کرد. با این حال اگر بند ب در پرونده‌ای اعمال شود، "
            "تبصره ۳ ماده ۲۲ مانع اعمال جریمه‌های بندهای الف و ت است؛ بنابراین جمع خودکار این جرایم مجاز نیست."
        )
        question.rationales["B"] = (
            "درست است؛ ثبت بخشی از فروش از طریق سامانه یا انجام بخشی از فروش با کارتخوان/درگاه، "
            "مانع اعمال بند ب از بابت عدم استفاده از پایانه/حافظه است. در این فرض، بند الف برای فروش "
            "فاقد صورتحساب جداگانه بررسی می‌شود؛ اما اگر بند ب اعمال شود، تبصره ۳ ماده ۲۲ جریمه‌های "
            "بندهای الف و ت را منتفی می‌کند."
        )
        question.is_active = False
        question.save(update_fields=[
            "explanation", "rationales", "is_active", "updated_at",
        ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0054_correct_taxpayer_circular32_scope_and_dates"),
    ]

    operations = [
        migrations.RunPython(clarify_article22_penalty_overlap, migrations.RunPython.noop),
    ]

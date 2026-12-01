from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def strengthen_corporate_fiscal_year_question(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    question = Question.objects.filter(content=content, position=1).first()
    if question is None:
        return

    question.prompt = (
        "شرکت «پارس» طبق اساسنامه، سال مالی خود را از اول آبان تا پایان مهر سال بعد تعیین کرده است. "
        "در سال مالی منتهی به ۳۰ مهر ۱۴۰۵، شرکت به استناد یک قانون خاص مدعی معافیت مالیاتی کامل است. "
        "مدیر مالی دو تصمیم می‌گیرد: چون دوره مالی با سال شمسی منطبق نیست، اظهارنامه را چهار ماه پس از پایان اسفند می‌دهد؛ "
        "و چون مالیات متعلق صفر است، ترازنامه و حساب سود و زیان را نیز تسلیم نمی‌کند. "
        "با فرض اعتبار سال مالی مندرج در اساسنامه و نبود تمدید یا حکم خاص دیگر، کدام ارزیابی از این دو تصمیم با مواد ۱۱۰ و ۱۵۵ سازگار است؟"
    )
    question.options = [
        {"key": "A", "text": "هر دو تصمیم صحیح‌اند؛ سال شمسی همیشه مبدأ مهلت اشخاص حقوقی است و معافیت کامل، تکلیف اظهارنامه را هم از بین می‌برد."},
        {"key": "B", "text": "فقط تصمیم نخست صحیح است؛ مهلت چهارماهه از پایان اسفند محاسبه می‌شود، اما شرکت معاف همچنان باید صورت‌های مالی را تسلیم کند."},
        {"key": "C", "text": "هر دو تصمیم نادرست‌اند؛ مهلت چهارماهه از پایان سال مالی شرکت در ۳۰ مهر محاسبه می‌شود و معافیت از مالیات متعلق، تکلیف تسلیم اظهارنامه و صورت‌های مالی را حذف نمی‌کند."},
        {"key": "D", "text": "فقط تصمیم دوم صحیح است؛ شرکت معاف باید اظهارنامه بدهد، اما مهلت آن چهار ماه پس از تصویب صورت‌های مالی در مجمع آغاز می‌شود."},
    ]
    question.correct_option_key = "C"
    question.rationales = {
        "A": "نادرست است؛ ماده ۱۵۵ برای شخص حقوقی با سال مالی غیرمنطبق با سال مالیاتی، پایان سال مالی خود شخص را مبنای مهلت قرار می‌دهد و ماده ۱۱۰ تکلیف اظهارنامه را در دوران معافیت نیز برقرار می‌داند.",
        "B": "نادرست است؛ بخش دوم گزاره درباره باقی‌ماندن تکلیف گزارش‌دهی درست است، اما مبدأ محاسبه مهلت برای این شرکت پایان سال مالی اساسنامه‌ای در ۳۰ مهر است، نه پایان اسفند.",
        "C": "درست است؛ باید دو حکم مستقل را هم‌زمان اعمال کرد: مهلت چهارماهه پس از پایان سال مالی غیرمنطبق با سال شمسی و استمرار تکلیف اظهارنامه و صورت‌های مالی در دوران معافیت.",
        "D": "نادرست است؛ تسلیم اظهارنامه در دوران معافیت لازم است، اما تصویب صورت‌های مالی در مجمع مبدأ مستقل مقرر در مواد ۱۱۰ و ۱۵۵ نیست.",
    }
    question.explanation = (
        "این سؤال دو قاعده را به‌صورت هم‌زمان می‌سنجد: ابتدا سال مالی معتبر شرکت را از اساسنامه تشخیص دهید و مهلت چهارماهه را از پایان همان دوره محاسبه کنید؛ "
        "سپس معافیت از مالیات متعلق را از تکلیف شکلی تسلیم اظهارنامه و صورت‌های مالی جدا سازید. درست بودن یکی از دو گزاره مدیر مالی، گزاره دیگر را تصحیح نمی‌کند."
    )
    question.trap_type = "combined_fiscal_year_and_exemption_filing"
    question.difficulty = "advanced"
    question.is_active = False
    question.save(update_fields=[
        "prompt", "options", "correct_option_key", "rationales",
        "explanation", "trap_type", "difficulty", "is_active", "updated_at",
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0016_clear_unverified_circular_effective_date"),
    ]

    operations = [
        migrations.RunPython(
            strengthen_corporate_fiscal_year_question,
            migrations.RunPython.noop,
        ),
    ]

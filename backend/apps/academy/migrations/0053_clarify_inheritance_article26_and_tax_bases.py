from datetime import date

from django.db import migrations


CONTENT_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"


def clarify_article_26_and_inheritance_calculation(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    marker = "### ۳-۱. دو تاریخ متفاوت را با هم خلط نکنید"
    addition = (
        "\n\n" + marker + "\n\n"
        "در پرونده ارث، **ارزش‌گذاری برای کسر دیون** را با **مأخذ محاسبه مالیات هر دارایی** یکی نگیرید. "
        "ماده ۲۶ برای اظهارنامه و رسیدگی به دیون، واجبات و هزینه کفن‌ودفن، ارزش روز ماترک در زمان فوت و تصریح مطالبات و بدهی‌ها را مطرح می‌کند؛ "
        "وراث برای استفاده از این سازوکار باید اظهارنامه موضوع ماده ۲۶ را ظرف یک سال از تاریخ فوت، همراه اسناد و مدارک لازم تسلیم کنند. "
        "دیون محقق باید مستند به مدارک قانونی باشد و اصالت آن به تأیید اداره مالیاتی صلاحیت‌دار برسد. "
        "در صورت تحقق شرایط بند «ب» ماده ۲۶، دیون، واجبات و هزینه‌های مقرر از ارزش روز دارایی‌های موضوع بندهای ۱ تا ۵ ماده ۱۷ کسر می‌شود؛ "
        "این کسر را نباید بدون بررسی به دارایی‌های بند ۶ ماده ۱۷ در خارج از کشور تعمیم داد.\n\n"
        "در مقابل، مأخذ مالیات نهایی هر دارایی مشمول، مطابق بند مربوط ماده ۱۷ و در تاریخ ثبت انتقال، پرداخت یا تحویل حسب مورد تعیین می‌شود. "
        "دادنامه شماره ۱۴۰۳۳۱۳۹۰۰۰۰۴۹۵۷۵۴ نیز میان ارزش روز زمان فوت برای تشخیص و کسر دیون و مأخذ ماده ۱۷ در زمان انتقال/پرداخت/تحویل تفکیک کرده است. "
        "بنابراین در مثال سپرده بانکی، مبلغ مفروض باید شامل سود متعلق تا تاریخ پرداخت یا ثبت انتقال باشد؛ "
        "در مثال خودرو، بهای اعلامی سازمان امور مالیاتی در تاریخ ثبت انتقال ملاک است.\n\n"
        "**دام زمانی:** صرف ارائه فهرست بدهی‌ها کافی نیست. مهلت یک‌ساله اظهارنامه ماده ۲۶ و اسناد اثباتی آن را کنترل کنید؛ "
        "این مهلت را با زمان محاسبه مالیات هر دارایی یا مهلت انتقال آن اشتباه نگیرید."
    )
    body = content.body or ""
    if marker not in body:
        body = body.rstrip() + addition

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
            "متوفی در تاریخ ۱/۱/۱۳۹۵ یا پس از آن فوت کرده و تنها وراث او یک برادر و یک خواهر هستند. "
            "اظهارنامه و اسناد موضوع ماده ۲۶ در مهلت قانونی ارائه شده و فرض می‌شود هیچ دین محقق، واجب مالی یا عبادی "
            "و هزینه کفن‌ودفن قابل کسری وجود ندارد. ماترک مورد محاسبه فقط شامل سپرده بانکی به مبلغ ۲٫۴ میلیارد ریال "
            "(با احتساب سود متعلق تا تاریخ پرداخت یا ثبت انتقال به وراث) و خودروی سواری با بهای اعلامی سازمان امور مالیاتی "
            "به مبلغ ۱٫۵ میلیارد ریال در تاریخ ثبت انتقال به نام وراث است. با فرض نبود معافیت یا حکم خاص، "
            "مالیات این دو قلم با اعمال مواد ۱۷ و ۱۸ و ضریب طبقه وراث چقدر است؟"
        )
        question.explanation = (
            "برادر و خواهر از وراث طبقه دوم ماده ۱۸ هستند؛ طبق تبصره ۲ ماده ۱۷ نرخ‌های طبقه اول دو برابر می‌شود. "
            "سپرده بانکی: ۲٫۴ میلیارد × ۳٪ × ۲ = ۱۴۴ میلیون ریال. "
            "خودرو: ۱٫۵ میلیارد × ۲٪ × ۲ = ۶۰ میلیون ریال. "
            "جمع مالیات دو قلم ۲۰۴ میلیون ریال است. مبلغ سپرده در سؤال شامل سود تا تاریخ پرداخت/انتقال و مبلغ خودرو "
            "بهای اعلامی سازمان در تاریخ ثبت انتقال است؛ بنابراین مأخذهای زمانی دو دارایی با هم خلط نشده‌اند."
        )
        question.is_active = False
        question.save(update_fields=[
            "prompt", "explanation", "is_active", "updated_at",
        ])

    Source.objects.get_or_create(
        content=content,
        title="دادنامه ۱۴۰۳۳۱۳۹۰۰۰۰۴۹۵۷۵۴ درباره تفکیک مأخذ ماده ۱۷ و کسر دیون ماده ۲۶",
        defaults={
            "source_type": "judicial_ruling",
            "citation": "دادنامه شماره ۱۴۰۳۳۱۳۹۰۰۰۰۴۹۵۷۵۴؛ هیأت تخصصی مالیاتی، بانکی دیوان عدالت اداری",
            "url": "https://hoghogh.ai/case-law/%D8%AA%D8%AE%D8%B5%D8%B5%DB%8C-%D9%85%D8%A7%D9%84%DB%8C%D8%A7%D8%AA%DB%8C-%D8%A8%D8%A7%D9%86%DA%A9%DB%8C-%D8%A7%D8%A8%D8%B7%D8%A7%D9%84-%D8%A8%D9%86%D8%AF-%DA%86-%D8%A8%D8%AE%D8%B4%D9%86%D8%A7%D9%85%D9%87-%D8%B4%D9%85%D8%A7%D8%B1%D9%87-%DB%B9-%DB%B9%DB%B5-%DB%B2%DB%B0%DB%B0-%D9%85%D9%88%D8%B1%D8%AE-%DB%B4-%DB%B2-%DB%B1%DB%B3%DB%B9%DB%B5-140331390000495754",
            "published_on": date(2024, 5, 20),
            "is_primary": False,
            "position": 3,
            "notes": "بازنشر ثانویه دادنامه؛ تفکیک ارزش روز زمان فوت برای کسر دیون موضوع ماده ۲۶ از مأخذ مقرر در ماده ۱۷ در تاریخ انتقال/پرداخت/تحویل را توضیح می‌دهد. نسخه رسمی دادنامه باید پیش از تأیید نهایی دریافت شود.",
        },
    )
    Source.objects.get_or_create(
        content=content,
        title="راهنمای سازمان امور مالیاتی درباره اظهارنامه و کسر دیون موضوع ماده ۲۶",
        defaults={
            "source_type": "guideline",
            "citation": "راهنمای مالیات بر ارث؛ نحوه رسیدگی به اظهارنامه و کسر دیون، واجبات و هزینه کفن‌ودفن",
            "url": "https://intatsp.ir/wp-content/uploads/2024/12/بروشور-مالیات-بر-ارث.pdf",
            "is_primary": False,
            "position": 4,
            "notes": "نسخه بروشور بازنشرشده؛ برای توضیح فرایند مفید است اما منبع اولیه قانون یا بخشنامه محسوب نمی‌شود. تطبیق نسخه رسمی از سازمان امور مالیاتی لازم است.",
        },
    )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0052_clarify_depreciation_sale_calculation_basis"),
    ]

    operations = [
        migrations.RunPython(
            clarify_article_26_and_inheritance_calculation,
            migrations.RunPython.noop,
        ),
    ]

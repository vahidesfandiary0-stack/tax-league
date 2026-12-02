from django.db import migrations


CONTENT_SLUG = "direct-tax-inheritance-tax-asset-categories-and-heir-classes"
SOURCE_TITLE = "راهنمای سازمان امور مالیاتی درباره اظهارنامه و کسر دیون موضوع ماده ۲۶"


def correct_inheritance_deposit_rate_guidance(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Source = apps.get_model("academy", "AcademySource")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    body = content.body or ""
    incorrect = (
        "نرخ ۳ درصد بند ۱ ماده ۱۷ برای سپرده‌های بانکی و مؤسسات اعتباری مشمول آن است. "
        "بروشور راهنمای سازمان امور مالیاتی، سپرده نزد بانک‌ها و مؤسسات اعتباری فاقد مجوز بانک مرکزی "
        "و بانک‌های خارجی را در توضیح بند ۳ (سایر حقوق مالی) با نرخ ۲ درصد ذکر می‌کند. "
        "بنابراین در سؤال محاسباتی، وصف مجاز بودن بانک/مؤسسه باید تصریح شود و نرخ ۳ درصد را نباید "
        "بدون بررسی وضعیت مؤسسه به همه سپرده‌ها تعمیم داد. این توضیح مبتنی بر بروشور راهنمایی است "
        "و پیش از انتشار نهایی باید با متن رسمی و آخرین دستورالعمل سازمان تطبیق داده شود."
    )
    corrected = (
        "نرخ ۳ درصد بند ۱ ماده ۱۷ برای سپرده‌های نزد بانک‌ها و اشخاصی اعمال می‌شود که به موجب تبصره ماده ۱۴۵، "
        "امتیازات و احکام مربوط به بانک‌ها به آنها تسری یافته است. بروشور «آشنایی با قانون و مقررات مالیات بر ارث» "
        "سازمان امور مالیاتی، سپرده‌های متوفی نزد مؤسسات اعتباری غیربانکی فاقد مجوز بانک مرکزی و بانک‌های خارجی "
        "را در ردیف سایر اموال و حقوق مالی موضوع بند ۳ ماده ۱۷ آورده که نرخ آن ۱۰ درصد ارزش روز در تاریخ انتقال/تحویل است. "
        "رأی شماره ۱۳۱۲ مورخ ۱۴۰۰/۱۱/۲۳ هیأت تخصصی مالیاتی، بانکی نیز در استدلال خود میان اشخاص موضوع تبصره ماده ۱۴۵ "
        "(نرخ بند ۱) و سایر اشخاص (نرخ بند ۳) تفکیک می‌کند. بنابراین نباید نرخ ۲ درصد را به این سپرده‌ها نسبت داد؛ "
        "نرخ ۲ درصد در جدول بروشور مربوط به ردیف دیگری است. این توضیح آموزشی است و پیش از انتشار نهایی باید با متن تنقیحی "
        "قانون و هر اصلاحیه یا دستورالعمل بعدی کنترل شود."
    )
    if incorrect in body:
        body = body.replace(incorrect, corrected)
    elif "سپرده نزد بانک‌ها و مؤسسات اعتباری فاقد مجوز بانک مرکزی" in body and "با نرخ ۲ درصد" in body:
        body = body.replace(
            "بروشور راهنمای سازمان امور مالیاتی، سپرده نزد بانک‌ها و مؤسسات اعتباری فاقد مجوز بانک مرکزی "
            "و بانک‌های خارجی را در توضیح بند ۳ (سایر حقوق مالی) با نرخ ۲ درصد ذکر می‌کند.",
            "بروشور سازمان امور مالیاتی، سپرده نزد مؤسسات اعتباری غیربانکی فاقد مجوز بانک مرکزی و بانک‌های خارجی "
            "را در ردیف سایر اموال و حقوق مالی موضوع بند ۳ ماده ۱۷ با نرخ ۱۰ درصد ارزش روز در تاریخ انتقال/تحویل درج می‌کند؛ "
            "نرخ ۲ درصد جدول مربوط به ردیف دیگری است.",
        )
    elif not (
        "مؤسسات اعتباری غیربانکی فاقد مجوز بانک مرکزی" in body
        and "با نرخ ۱۰ درصد ارزش روز" in body
        and "بند ۳ ماده ۱۷" in body
    ):
        raise RuntimeError(
            "Expected inheritance deposit-rate text was not found; "
            "review the lesson before applying this migration."
        )

    if body != (content.body or ""):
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

    Source.objects.filter(content=content, title=SOURCE_TITLE).update(
        url="https://intatsp.ir/wp-content/uploads/2024/12/بروشور-مالیات-بر-ارث.pdf",
        is_primary=False,
        notes=(
            "بروشور رسمی راهنمای سازمان امور مالیاتی کشور، معاونت درآمدهای مالیاتی و دفتر امور مؤدیان و خدمات مالیاتی، "
            "شهریور ۱۴۰۳؛ فایل مستقیماً از دامنه سازمان دریافت شده است. این سند منبع مستقیم برای محتوای راهنمایی سازمان است، "
            "اما جایگزین متن قانون/آیین‌نامه یا رأی قضایی نیست؛ is_primary=False حفظ می‌شود."
        ),
    )


class Migration(migrations.Migration):
    dependencies = [("academy", "0064_clarify_inheritance_bank_deposit_scope")]
    operations = [
        migrations.RunPython(
            correct_inheritance_deposit_rate_guidance,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations


CONTENT_SLUG = "corporate-income-tax-rate-tax-base-and-return-deadline"


def clarify_capital_gain_invoice_dates(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")

    content = Content.objects.filter(slug=CONTENT_SLUG).first()
    if content is None:
        return

    short_holding = Question.objects.filter(content=content, position=5).first()
    if short_holding is not None:
        short_holding.prompt = short_holding.prompt.replace(
            "پس از استقرار بستر اجرایی ماده ۱۶ مکرر به بهای ۵ میلیارد ریال تحصیل کرده و ۱۸ ماه بعد "
            "به بهای ۷ میلیارد ریال منتقل می‌کند.",
            "پس از استقرار بستر اجرایی ماده ۱۶ مکرر، صورتحساب الکترونیکی خرید آن به بهای ۵ میلیارد "
            "ریال صادر شده و دقیقاً ۱۸ ماه پس از تاریخ صدور همان صورتحساب، صورتحساب الکترونیکی انتقال "
            "آن به بهای ۷ میلیارد ریال صادر می‌شود.",
        )
        short_holding.rationales = dict(short_holding.rationales or {})
        short_holding.rationales["B"] = (
            (short_holding.rationales.get("B", "") + " همچنین دوره ۱۸ماهه در فرض سؤال، فاصله میان "
             "تاریخ صدور صورتحساب الکترونیکی خرید و صورتحساب الکترونیکی انتقال است؛ همان مبنایی که "
             "قانون برای تعیین دوره تملک مقرر کرده است.").strip()
        )
        short_holding.explanation = (
            (short_holding.explanation or "") + " مبنای دوره تملک در این مثال، فاصله تاریخ صدور "
            "صورتحساب الکترونیکی خرید تا تاریخ صدور صورتحساب الکترونیکی انتقال است."
        )
        short_holding.is_active = False
        short_holding.save(update_fields=[
            "prompt", "rationales", "explanation", "is_active", "updated_at",
        ])

    long_holding = Question.objects.filter(content=content, position=6).first()
    if long_holding is not None:
        long_holding.prompt = long_holding.prompt.replace(
            "به بهای ۶ میلیارد ریال تحصیل کرده و پس از ۳۰ ماه به بهای ۸ میلیارد ریال منتقل می‌کند.",
            "صورتحساب الکترونیکی خرید آن به بهای ۶ میلیارد ریال صادر شده و دقیقاً ۳۰ ماه پس از "
            "تاریخ صدور همان صورتحساب، صورتحساب الکترونیکی انتقال آن به بهای ۸ میلیارد ریال صادر می‌شود.",
        )
        long_holding.rationales = dict(long_holding.rationales or {})
        long_holding.rationales["B"] = (
            (long_holding.rationales.get("B", "") + " دوره ۳۰ماهه نیز طبق فرض سؤال از فاصله میان "
             "تاریخ صدور صورتحساب الکترونیکی خرید و صورتحساب الکترونیکی انتقال به دست می‌آید.").strip()
        )
        long_holding.explanation = (
            (long_holding.explanation or "") + " دوره تملک در این مثال بر مبنای فاصله تاریخ صدور "
            "صورتحساب الکترونیکی خرید تا تاریخ صدور صورتحساب الکترونیکی انتقال تعیین شده است."
        )
        long_holding.is_active = False
        long_holding.save(update_fields=[
            "prompt", "rationales", "explanation", "is_active", "updated_at",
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
        ("academy", "0045_clarify_capital_gain_activity_scope"),
    ]

    operations = [
        migrations.RunPython(
            clarify_capital_gain_invoice_dates,
            migrations.RunPython.noop,
        ),
    ]

from django.db import migrations, models


TRAP_TYPES = {
    "vat-input-credit-exempt-mixed-activities": {
        1: "credit_allocation_and_machinery_exception",
        2: "exempt_activity_machinery_exception",
        3: "refund_deadline_and_late_compensation",
    },
    "vat-unprocessed-agricultural-products-processing-boundary": {
        1: "unprocessed_product_and_post_harvest_operations",
        2: "judicial_ruling_scope_and_non_exhaustive_list",
        3: "penalty_for_tax_on_exempt_supply",
    },
    "direct-tax-depreciation-revaluation-disposal-loss": {
        1: "deductible_expense_conditions",
        2: "revaluation_and_tax_depreciation",
        3: "disposal_loss_tax_basis",
    },
}


def classify_existing_questions(apps, schema_editor):
    Content = apps.get_model("academy", "AcademyContent")
    Question = apps.get_model("academy", "AcademyQuizQuestion")
    for slug, positions in TRAP_TYPES.items():
        content = Content.objects.filter(slug=slug).first()
        if not content:
            continue
        for position, trap_type in positions.items():
            Question.objects.filter(content=content, position=position).update(
                trap_type=trap_type
            )


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0009_seed_depreciation_trapology"),
    ]

    operations = [
        migrations.AddField(
            model_name="academyquizquestion",
            name="trap_type",
            field=models.CharField(blank=True, db_index=True, default="", max_length=80),
            preserve_default=False,
        ),
        migrations.RunPython(classify_existing_questions, migrations.RunPython.noop),
    ]

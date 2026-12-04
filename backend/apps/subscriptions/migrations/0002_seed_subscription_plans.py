from django.db import migrations


DEFAULT_PLANS = (
    {
        "period": "monthly",
        "title": "اشتراک ماهانه",
        "duration_days": 30,
        "price_irr": 1_990_000,
        "is_active": True,
    },
    {
        "period": "quarterly",
        "title": "اشتراک سه‌ماهه",
        "duration_days": 90,
        "price_irr": 4_990_000,
        "is_active": True,
    },
    {
        "period": "annual",
        "title": "اشتراک سالانه",
        "duration_days": 365,
        "price_irr": 14_990_000,
        "is_active": True,
    },
)


def seed_default_subscription_plans(apps, schema_editor):
    SubscriptionPlan = apps.get_model("subscriptions", "SubscriptionPlan")
    database = schema_editor.connection.alias
    for plan in DEFAULT_PLANS:
        SubscriptionPlan.objects.using(database).get_or_create(
            period=plan["period"],
            defaults=plan,
        )


class Migration(migrations.Migration):
    dependencies = [
        ("subscriptions", "0001_initial"),
    ]

    operations = [
        migrations.RunPython(
            seed_default_subscription_plans,
            migrations.RunPython.noop,
        ),
    ]

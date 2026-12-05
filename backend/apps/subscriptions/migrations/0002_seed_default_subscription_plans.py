from django.db import migrations


DEFAULT_PLANS = (
    {
        "period": "monthly",
        "title": "اشتراک یک‌ماهه",
        "duration_days": 30,
        "price_irr": 1_990_000,
    },
    {
        "period": "quarterly",
        "title": "اشتراک سه‌ماهه",
        "duration_days": 90,
        "price_irr": 4_990_000,
    },
    {
        "period": "annual",
        "title": "اشتراک یک‌ساله",
        "duration_days": 365,
        "price_irr": 14_990_000,
    },
)


def seed_default_subscription_plans(apps, schema_editor):
    SubscriptionPlan = apps.get_model("subscriptions", "SubscriptionPlan")
    for plan in DEFAULT_PLANS:
        SubscriptionPlan.objects.get_or_create(
            period=plan["period"],
            defaults={
                "title": plan["title"],
                "duration_days": plan["duration_days"],
                "price_irr": plan["price_irr"],
                "is_active": True,
            },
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

# Matches the migration already applied on the production database.
import uuid
import django.db.models.deletion
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("payments", "0003_purchasedexamaccess"),
    ]

    operations = [
        migrations.CreateModel(
            name="BazaarSubscriptionPurchase",
            fields=[
                ("id", models.UUIDField(default=uuid.uuid4, editable=False, primary_key=True, serialize=False)),
                ("product_id", models.CharField(max_length=100)),
                ("purchase_token_hash", models.CharField(max_length=64, unique=True)),
                ("linked_subscription_token_hash", models.CharField(blank=True, max_length=64)),
                ("purchased_at", models.DateTimeField()),
                ("valid_until", models.DateTimeField()),
                ("auto_renewing", models.BooleanField(default=False)),
                ("verified_at", models.DateTimeField()),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("order", models.OneToOneField(on_delete=django.db.models.deletion.PROTECT, related_name="bazaar_purchase", to="payments.paymentorder")),
            ],
            options={
                "ordering": ["-verified_at"],
                "indexes": [models.Index(fields=["product_id", "valid_until"], name="bazaar_sku_valid_idx")],
            },
        ),
    ]

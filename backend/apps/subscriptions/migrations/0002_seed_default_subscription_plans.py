from django.db import migrations


# Default plans are created lazily by the authenticated catalog endpoint.
# Keeping this migration data-free avoids pre-populating test databases and
# colliding with existing tests or installations that define their own plans.


class Migration(migrations.Migration):
    dependencies = [
        ("subscriptions", "0001_initial"),
    ]

    operations = []

from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("exams", "0007_attempt_premium_analysis_and_protect_reservation"),
    ]

    operations = [
        migrations.AddField(
            model_name="attemptanswer",
            name="time_spent_seconds",
            field=models.PositiveIntegerField(default=0),
        ),
        migrations.AddField(
            model_name="attemptanswer",
            name="confidence_level",
            field=models.PositiveSmallIntegerField(blank=True, null=True),
        ),
    ]

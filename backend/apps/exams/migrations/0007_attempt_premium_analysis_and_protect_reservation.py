from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [
        ("exams", "0006_night_exam_question_reservation"),
    ]

    operations = [
        migrations.AddField(
            model_name="attemptquestion",
            name="premium_analysis",
            field=models.JSONField(blank=True, default=dict),
        ),
        migrations.AddField(
            model_name="attemptquestion",
            name="source_reference",
            field=models.CharField(blank=True, max_length=500),
        ),
        migrations.AlterField(
            model_name="nightexamquestionreservation",
            name="exam",
            field=models.ForeignKey(
                on_delete=django.db.models.deletion.PROTECT,
                related_name="question_reservations",
                to="exams.exam",
            ),
        ),
    ]

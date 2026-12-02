import uuid

import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("academy", "0005_academycontent_author"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="AcademyQuizQuestion",
            fields=[
                ("id", models.UUIDField(default=uuid.uuid4, editable=False, primary_key=True, serialize=False)),
                ("prompt", models.TextField()),
                ("options", models.JSONField(default=list)),
                ("correct_option_key", models.CharField(max_length=1)),
                ("rationales", models.JSONField(default=dict)),
                ("explanation", models.TextField(blank=True)),
                ("difficulty", models.CharField(choices=[("standard", "استاندارد"), ("hard", "دشوار"), ("advanced", "پیشرفته")], default="standard", max_length=12)),
                ("position", models.PositiveSmallIntegerField(default=0)),
                ("is_active", models.BooleanField(db_index=True, default=False)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("content", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="quiz_questions", to="academy.academycontent")),
            ],
            options={"ordering": ["position", "created_at"]},
        ),
        migrations.CreateModel(
            name="AcademyQuizAttempt",
            fields=[
                ("id", models.UUIDField(default=uuid.uuid4, editable=False, primary_key=True, serialize=False)),
                ("total_questions", models.PositiveSmallIntegerField(default=0)),
                ("correct_answers", models.PositiveSmallIntegerField(default=0)),
                ("started_at", models.DateTimeField(auto_now_add=True)),
                ("completed_at", models.DateTimeField(blank=True, null=True)),
                ("content", models.ForeignKey(on_delete=django.db.models.deletion.PROTECT, related_name="quiz_attempts", to="academy.academycontent")),
                ("user", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="academy_quiz_attempts", to=settings.AUTH_USER_MODEL)),
            ],
            options={"ordering": ["-started_at"]},
        ),
        migrations.CreateModel(
            name="AcademyQuizAnswer",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("selected_option_key", models.CharField(blank=True, max_length=1)),
                ("is_correct", models.BooleanField(default=False)),
                ("review_snapshot", models.JSONField(default=dict)),
                ("answered_at", models.DateTimeField(auto_now_add=True)),
                ("attempt", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="answers", to="academy.academyquizattempt")),
                ("question", models.ForeignKey(on_delete=django.db.models.deletion.PROTECT, related_name="submitted_answers", to="academy.academyquizquestion")),
            ],
            options={"ordering": ["question__position", "answered_at"]},
        ),
        migrations.AddConstraint(
            model_name="academyquizanswer",
            constraint=models.UniqueConstraint(fields=("attempt", "question"), name="academy_quiz_attempt_question_uniq"),
        ),
    ]

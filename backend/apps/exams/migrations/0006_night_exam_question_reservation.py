from django.db import migrations, models
import django.db.models.deletion


def reserve_existing_night_exam_questions(apps, schema_editor):
    Exam = apps.get_model("exams", "Exam")
    ExamQuestion = apps.get_model("exams", "ExamQuestion")
    Reservation = apps.get_model("exams", "NightExamQuestionReservation")
    db = schema_editor.connection.alias

    published_ids = list(
        Exam.objects.using(db).filter(
            kind="night", status="published"
        ).values_list("id", flat=True)
    )
    rows = list(
        ExamQuestion.objects.using(db).filter(
            exam_id__in=published_ids
        ).values_list("exam_id", "question_id")
    )

    owners = {}
    conflicts = []
    for exam_id, question_id in rows:
        previous = owners.get(question_id)
        if previous is not None and previous != exam_id:
            conflicts.append((str(question_id), str(previous), str(exam_id)))
        else:
            owners[question_id] = exam_id

    if conflicts:
        sample = "; ".join(
            f"question={q}, exams={a}/{b}" for q, a, b in conflicts[:10]
        )
        raise RuntimeError(
            "Existing published night exams share questions; resolve before "
            f"migration. Conflicts: {sample}"
        )

    Reservation.objects.using(db).bulk_create([
        Reservation(exam_id=exam_id, question_id=question_id)
        for question_id, exam_id in owners.items()
    ])


class Migration(migrations.Migration):
    dependencies = [
        ("exams", "0005_alter_exam_kind"),
        ("questions", "0001_initial"),
    ]

    operations = [
        migrations.CreateModel(
            name="NightExamQuestionReservation",
            fields=[
                ("id", models.BigAutoField(
                    auto_created=True, primary_key=True,
                    serialize=False, verbose_name="ID"
                )),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("exam", models.ForeignKey(
                    on_delete=django.db.models.deletion.CASCADE,
                    related_name="question_reservations",
                    to="exams.exam",
                )),
                ("question", models.ForeignKey(
                    on_delete=django.db.models.deletion.PROTECT,
                    related_name="night_exam_reservations",
                    to="questions.question",
                )),
            ],
        ),
        migrations.RunPython(
            reserve_existing_night_exam_questions,
            migrations.RunPython.noop,
        ),
        migrations.AddConstraint(
            model_name="nightexamquestionreservation",
            constraint=models.UniqueConstraint(
                fields=("question",),
                name="uq_night_exam_reserved_question",
            ),
        ),
    ]
}

import pytest
from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APIClient

from apps.exams.models import AttemptAnswer, AttemptOption, Exam, ExamQuestion
from apps.questions.models import Question, QuestionOption


@pytest.mark.django_db
def test_participant_can_start_answer_resume_and_finalize_exam_through_api():
    user = get_user_model().objects.create_user(phone_number="09127770001", display_name="آزمون کننده")
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX,
        prompt="نرخ نمونه چقدر است؟",
        author=user,
    )
    correct = QuestionOption.objects.create(
        question=question, position=1, text="گزینه الف", is_correct=True,
    )
    QuestionOption.objects.create(
        question=question, position=2, text="گزینه ب", is_correct=False,
    )
    QuestionOption.objects.create(
        question=question, position=3, text="گزینه ج", is_correct=False,
    )
    QuestionOption.objects.create(
        question=question, position=4, text="گزینه د", is_correct=False,
    )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])
    # Legacy paid metadata must not block a user from starting an exam.
    exam = Exam.objects.create(
        title="آزمون API", kind=Exam.Kind.DAILY, duration_minutes=20,
        max_attempts=1, requires_purchase=True, price_irr=1000,
    )
    ExamQuestion.objects.create(
        exam=exam, question=question, position=1,
        points_correct=10, points_wrong=-3,
    )
    exam.status = Exam.Status.PUBLISHED
    exam.save(update_fields=["status"])

    client = APIClient()
    client.force_authenticate(user=user)

    started = client.post(reverse("exam-start", args=[exam.pk]), {}, format="json")
    assert started.status_code == 200
    attempt_id = started.data["id"]
    question_data = started.data["questions"][0]
    assert "is_correct" not in question_data["options"][0]
    assert "explanation" not in question_data

    correct_snapshot_option = AttemptOption.objects.get(
        attempt_question_id=question_data["id"], source_option_id=correct.pk,
    )
    answered = client.post(
        reverse("attempt-answer", args=[attempt_id]),
        {"question_id": question_data["id"], "option_id": correct_snapshot_option.pk},
        format="json",
    )
    assert answered.status_code == 200

    wrong_snapshot_option = AttemptOption.objects.filter(
        attempt_question_id=question_data["id"], is_correct=False,
    ).first()
    batch = client.post(
        reverse("attempt-answer-batch", args=[attempt_id]),
        {
            "answers": [{
                "question_id": question_data["id"],
                "option_id": correct_snapshot_option.pk,
                "time_spent_seconds": 17,
                "confidence_level": 4,
            }]
        },
        format="json",
    )
    assert batch.status_code == 200
    assert batch.data == {"saved": True, "saved_count": 1}
    saved_answer = AttemptAnswer.objects.get(
        attempt_question_id=question_data["id"]
    )
    assert saved_answer.selected_option_id == correct_snapshot_option.pk
    assert saved_answer.time_spent_seconds == 17
    assert saved_answer.confidence_level == 4

    # The entire batch is atomic: an invalid item rolls back earlier items.
    rejected_batch = client.post(
        reverse("attempt-answer-batch", args=[attempt_id]),
        {
            "answers": [
                {
                    "question_id": question_data["id"],
                    "option_id": wrong_snapshot_option.pk,
                },
                {"question_id": 999999, "option_id": 999999},
            ]
        },
        format="json",
    )
    assert rejected_batch.status_code == 400
    saved_answer.refresh_from_db()
    assert saved_answer.selected_option_id == correct_snapshot_option.pk

    # An existing attempt must remain resumable even if the user's name is blank.
    user.display_name = ""
    user.save(update_fields=["display_name"])

    resumed = client.post(reverse("exam-start", args=[exam.pk]), {}, format="json")
    assert resumed.status_code == 200
    assert resumed.data["id"] == attempt_id
    assert resumed.data["questions"][0]["selected_option_id"] == correct_snapshot_option.pk

    from apps.exams.models import ExamAttempt
    assert ExamAttempt.objects.filter(user=user, exam=exam).count() == 1

    result = client.post(reverse("attempt-finalize", args=[attempt_id]), {}, format="json")
    assert result.status_code == 200
    assert result.data["score"] == 10
    assert result.data["correct_count"] == 1
    assert result.data["wrong_count"] == 0

    # A new attempt must be blocked until the user registers a name.
    blocked = client.post(reverse("exam-start", args=[exam.pk]), {}, format="json")
    assert blocked.status_code == 400
    assert blocked.status_code == 400
    assert ExamAttempt.objects.filter(user=user, exam=exam).count() == 1
    assert ExamAttempt.objects.filter(user=user, exam=exam).count() == 1



@pytest.mark.django_db
def test_participant_without_display_name_cannot_start_new_exam():
    user = get_user_model().objects.create_user(phone_number="09127770002")
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX,
        prompt="سؤال آزمایشی",
        author=user,
    )
    for position in range(1, 5):
        QuestionOption.objects.create(
            question=question,
            position=position,
            text="گزینه %s" % position,
            is_correct=(position == 1),
        )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])
    exam = Exam.objects.create(
        title="آزمون بدون نام", kind=Exam.Kind.DAILY,
        duration_minutes=20, max_attempts=1,
    )
    ExamQuestion.objects.create(
        exam=exam, question=question, position=1,
        points_correct=10, points_wrong=-3,
    )
    exam.status = Exam.Status.PUBLISHED
    exam.save(update_fields=["status"])

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.post(reverse("exam-start", args=[exam.pk]), {}, format="json")

    assert response.status_code == 400
    assert "نام و نام خانوادگی" in str(response.data)
    from apps.exams.models import ExamAttempt
    assert not ExamAttempt.objects.filter(user=user, exam=exam).exists()

import pytest
from datetime import timedelta
from django.contrib.auth import get_user_model
from django.core.exceptions import ValidationError
from django.utils import timezone

from apps.exams.models import AttemptOption, Exam, ExamAttempt, ExamQuestion
from apps.exams.services import finalize_attempt, publish_exam, save_answer, start_attempt
from apps.questions.models import Question, QuestionOption


@pytest.mark.django_db
def test_scheduled_exam_gives_every_participant_the_same_server_deadline(monkeypatch):
    user_model = get_user_model()
    owner = user_model.objects.create_user(phone_number="09120000001", display_name="کاربر آزمایشی")
    first = user_model.objects.create_user(phone_number="09120000002", display_name="کاربر آزمایشی")
    second = user_model.objects.create_user(phone_number="09120000003", display_name="کاربر آزمایشی")
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX, prompt="سؤال زمان‌بندی", author=owner,
    )
    for position in range(1, 5):
        QuestionOption.objects.create(
            question=question, position=position, text=f"گزینه {position}",
            is_correct=(position == 1),
        )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])

    scheduled_start = timezone.now() - timedelta(minutes=2)
    exam = Exam.objects.create(
        title="آزمون سراسری", kind=Exam.Kind.WEEKLY, duration_minutes=30,
        starts_at=scheduled_start, ends_at=scheduled_start + timezone.timedelta(minutes=30),
    )
    ExamQuestion.objects.create(exam=exam, question=question, position=1)
    publish_exam(exam.pk)

    first_now = scheduled_start + timezone.timedelta(minutes=2)
    monkeypatch.setattr("apps.exams.services.timezone.now", lambda: first_now)
    first_attempt = start_attempt(exam.pk, first)

    later_now = scheduled_start + timezone.timedelta(minutes=12)
    monkeypatch.setattr("apps.exams.services.timezone.now", lambda: later_now)
    second_attempt = start_attempt(exam.pk, second)
    # Repeated starts by the same participant resume the existing attempt.
    repeated_first_attempt = start_attempt(exam.pk, first)

    expected_deadline = scheduled_start + timezone.timedelta(minutes=30)
    assert first_attempt.started_at == scheduled_start
    assert second_attempt.started_at == scheduled_start
    assert first_attempt.deadline_at == expected_deadline
    assert second_attempt.deadline_at == expected_deadline
    assert repeated_first_attempt.pk == first_attempt.pk


@pytest.mark.django_db
def test_scheduled_exam_cannot_be_finalized_before_shared_deadline(monkeypatch):
    user_model = get_user_model()
    owner = user_model.objects.create_user(phone_number="09120000011", display_name="کاربر آزمایشی")
    participant = user_model.objects.create_user(phone_number="09120000012", display_name="کاربر آزمایشی")
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX, prompt="سؤال پایان", author=owner,
    )
    for position in range(1, 5):
        QuestionOption.objects.create(
            question=question, position=position, text=f"گزینه {position}",
            is_correct=(position == 1),
        )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])
    scheduled_start = timezone.now() - timezone.timedelta(seconds=10)
    exam = Exam.objects.create(
        title="آزمون پایان مشترک", kind=Exam.Kind.WEEKLY, duration_minutes=20,
        starts_at=scheduled_start,
    )
    ExamQuestion.objects.create(exam=exam, question=question, position=1)
    publish_exam(exam.pk)
    attempt = start_attempt(exam.pk, participant)

    monkeypatch.setattr(
        "apps.exams.services.timezone.now",
        lambda: scheduled_start + timezone.timedelta(seconds=30),
    )
    with pytest.raises(ValidationError, match="پیش از زمان پایان"):
        finalize_attempt(attempt.pk, participant)
    attempt.refresh_from_db()
    assert attempt.status == ExamAttempt.Status.IN_PROGRESS

@pytest.mark.django_db
def test_night_exam_late_joiners_share_the_original_deadline(monkeypatch):
    user_model = get_user_model()
    owner = user_model.objects.create_user(phone_number="09120000021", display_name="کاربر آزمایشی")
    first = user_model.objects.create_user(phone_number="09120000022", display_name="کاربر آزمایشی")
    late = user_model.objects.create_user(phone_number="09120000023", display_name="کاربر آزمایشی")
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX, prompt="سؤال شبانه مشترک", author=owner,
    )
    for position in range(1, 5):
        QuestionOption.objects.create(
            question=question, position=position, text=f"گزینه {position}",
            is_correct=(position == 1),
        )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])

    scheduled_start = timezone.now() - timedelta(seconds=10)
    scheduled_end = scheduled_start + timedelta(minutes=45)
    exam = Exam.objects.create(
        title="آزمون شبانه با مهلت مشترک", kind=Exam.Kind.NIGHT,
        duration_minutes=30, starts_at=scheduled_start, ends_at=scheduled_end,
        counts_for_league=True, requires_purchase=False,
    )
    ExamQuestion.objects.create(exam=exam, question=question, position=1)
    publish_exam(exam.pk)

    first_now = scheduled_start + timedelta(seconds=5)
    monkeypatch.setattr("apps.exams.services.timezone.now", lambda: first_now)
    first_attempt = start_attempt(exam.pk, first)

    late_now = scheduled_start + timedelta(seconds=25)
    monkeypatch.setattr("apps.exams.services.timezone.now", lambda: late_now)
    late_attempt = start_attempt(exam.pk, late)

    expected_deadline = scheduled_end
    assert first_attempt.deadline_at == expected_deadline
    assert late_attempt.deadline_at == expected_deadline
    assert late_attempt.started_at == late_now

    after_deadline = scheduled_end + timedelta(seconds=1)
    monkeypatch.setattr("apps.exams.services.timezone.now", lambda: after_deadline)

    # A participant with an unfinished night attempt resumes it after the
    # official deadline so locally journaled offline answers can be recovered.
    resumed_attempt = start_attempt(exam.pk, first)
    assert resumed_attempt.pk == first_attempt.pk

    too_late = user_model.objects.create_user(phone_number="09120000024", display_name="کاربر آزمایشی")
    with pytest.raises(ValidationError, match="مهلت آزمون شبانه"):
        start_attempt(exam.pk, too_late)




@pytest.mark.django_db
def test_night_exam_accepts_answer_during_shared_sync_grace(monkeypatch):
    user_model = get_user_model()
    owner = user_model.objects.create_user(
        phone_number="09120000101", display_name="مالک آزمون"
    )
    participant = user_model.objects.create_user(
        phone_number="09120000102", display_name="شرکت‌کننده آزمون"
    )
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX,
        prompt="پاسخ در مهلت همگام‌سازی",
        author=owner,
    )
    for position in range(1, 5):
        QuestionOption.objects.create(
            question=question,
            position=position,
            text=f"گزینه {position}",
            is_correct=(position == 1),
        )
    question.status = Question.Status.PUBLISHED
    question.save(update_fields=["status"])

    scheduled_start = timezone.now() - timedelta(minutes=2)
    scheduled_end = scheduled_start + timedelta(minutes=20)
    exam = Exam.objects.create(
        title="آزمون شبانه مهلت همگام‌سازی",
        kind=Exam.Kind.NIGHT,
        duration_minutes=20,
        starts_at=scheduled_start,
        ends_at=scheduled_end,
        counts_for_league=True,
        requires_purchase=False,
        price_irr=0,
    )
    ExamQuestion.objects.create(exam=exam, question=question, position=1)
    publish_exam(exam.pk)
    attempt = start_attempt(exam.pk, participant)
    attempt_question = attempt.questions.get()
    option = AttemptOption.objects.get(
        attempt_question=attempt_question, is_correct=True
    )

    monkeypatch.setattr(
        "apps.exams.services.timezone.now",
        lambda: attempt.deadline_at + timedelta(seconds=59),
    )
    saved = save_answer(attempt.pk, attempt_question.pk, option.pk, participant)
    assert saved.selected_option_id == option.pk
    with pytest.raises(ValidationError):
        finalize_attempt(attempt.pk, participant)

    monkeypatch.setattr(
        "apps.exams.services.timezone.now",
        lambda: attempt.deadline_at + timedelta(seconds=60),
    )
    # The 60-second period is the normal synchronization grace, not a hard
    # data-loss cutoff. The still-open attempt can accept recovery uploads.
    recovered = save_answer(attempt.pk, attempt_question.pk, option.pk, participant)
    assert recovered.selected_option_id == option.pk

    monkeypatch.setattr(
        "apps.exams.services.timezone.now",
        lambda: attempt.deadline_at + timedelta(seconds=61),
    )
    finalized = finalize_attempt(attempt.pk, participant)
    assert finalized.status == ExamAttempt.Status.SUBMITTED
    assert finalized.correct_count == 1

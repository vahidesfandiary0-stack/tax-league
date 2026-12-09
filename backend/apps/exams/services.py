from datetime import timedelta
import random

from django.core.exceptions import ValidationError
from django.db import transaction
from django.utils import timezone

from .models import (
    AttemptAnswer, AttemptOption, AttemptQuestion, Exam, ExamAttempt,
    ExamQuestion,
)


def _render_variant_text(template, values):
    if not values:
        return template
    try:
        return template.format_map(values)
    except (KeyError, ValueError, IndexError) as exc:
        raise ValidationError("قالب سؤال یا گزینه با متغیرهای تعریف‌شده سازگار نیست.") from exc


def _render_premium_value(value, variables):
    if isinstance(value, str):
        return _render_variant_text(value, variables)
    if isinstance(value, list):
        return [_render_premium_value(item, variables) for item in value]
    if isinstance(value, dict):
        return {
            key: _render_premium_value(item, variables)
            for key, item in value.items()
        }
    return value


def _render_premium_analysis(template, variables):
    if not isinstance(template, dict):
        return {}
    if not variables:
        return template
    try:
        return _render_premium_value(template, variables)
    except ValidationError:
        # Never expose analysis whose placeholders could not be resolved for
        # this exact rendered question variant.
        safe_copy = dict(template)
        safe_copy["is_ready"] = False
        return safe_copy


def _build_attempt_question(attempt, item, rng, position):
    question = item.question
    config = question.variant_config or {}
    variables_config = config.get("variables", {})
    if not isinstance(variables_config, dict):
        raise ValidationError("تعریف متغیرهای سؤال نامعتبر است.")
    values = {}
    for name, spec in variables_config.items():
        if not isinstance(name, str) or not name.isidentifier() or not isinstance(spec, dict):
            raise ValidationError("تعریف متغیر عددی سؤال نامعتبر است.")
        minimum, maximum = spec.get("min"), spec.get("max")
        step = spec.get("step", 1)
        if (not isinstance(minimum, int) or isinstance(minimum, bool)
                or not isinstance(maximum, int) or isinstance(maximum, bool)
                or not isinstance(step, int) or isinstance(step, bool)
                or step < 1 or maximum < minimum or (maximum - minimum) // step > 100000):
            raise ValidationError("بازه یا گام متغیر عددی سؤال نامعتبر است.")
        values[name] = minimum + rng.randrange((maximum - minimum) // step + 1) * step

    snapshot = AttemptQuestion.objects.create(
        attempt=attempt, source_question_id=question.pk, position=position,
        prompt=_render_variant_text(question.prompt, values),
        explanation=_render_variant_text(question.explanation, values),
        source_reference=question.source_reference,
        premium_analysis=_render_premium_analysis(question.premium_analysis or {}, values),
        subject=question.subject, points_correct=item.points_correct,
        points_wrong=item.points_wrong,
    )
    options = list(question.options.all())
    rng.shuffle(options)
    for position, option in enumerate(options, start=1):
        AttemptOption.objects.create(
            attempt_question=snapshot, source_option_id=option.pk,
            position=position, text=_render_variant_text(option.text, values),
            is_correct=option.is_correct,
        )
    return snapshot


def start_attempt(exam_id, user):
    attempt, admission_error = _start_attempt(exam_id, user)
    if admission_error:
        raise ValidationError(admission_error)
    return attempt


@transaction.atomic
def _start_attempt(exam_id, user):
    # Serialize starts only for the same participant. Locking the shared Exam row
    # here would queue every participant behind one database row at the league start.
    user = user.__class__.objects.select_for_update().get(pk=user.pk)
    exam = Exam.objects.get(pk=exam_id, status=Exam.Status.PUBLISHED)
    now = timezone.now()
    is_night = exam.kind == Exam.Kind.NIGHT

    # Resume an existing active attempt before checking admission windows,
    # purchase status, or the current question list. Its stored deadline is
    # authoritative and later exam edits must not interrupt that participant.
    existing = ExamAttempt.objects.select_for_update().filter(
        exam=exam, user=user
    ).order_by("-started_at").first()
    if existing:
        if existing.status == ExamAttempt.Status.IN_PROGRESS:
            if existing.deadline_at > now:
                return existing, False
            if (
                is_night
                and existing.deadline_at + timedelta(seconds=NIGHT_SYNC_GRACE_SECONDS) > now
            ):
                # Keep the same attempt available for local answer-journal sync.
                return existing, False
            finalize_attempt(existing.pk, user, auto=is_night)
            # Return the error to the non-atomic wrapper so the finalized
            # EXPIRED state commits instead of being rolled back by an
            # exception raised inside this transaction.
            return existing, "هر کاربر فقط یک‌بار مجاز به شرکت در هر آزمون است."
        return existing, "هر کاربر فقط یک‌بار مجاز به شرکت در هر آزمون است."

    # Admission and eligibility rules apply only when creating a new attempt.
    if is_night:
        if (
            not exam.counts_for_league
            or exam.requires_purchase
            or exam.price_irr != 0
        ):
            raise ValidationError("آزمون شبانه رسمی باید رایگان و مؤثر در لیگ باشد.")
        # Each participant starts at their own chosen time after publication.
        # The per-attempt deadline is calculated from this server timestamp;
        # exam-level starts_at/ends_at never gate night-exam admission.
        shared_deadline = None
    else:
        if exam.starts_at and now < exam.starts_at:
            raise ValidationError("زمان شروع آزمون فرا نرسیده است.")
        # Other scheduled exams retain their shared start/deadline behavior.
        if exam.starts_at:
            shared_deadline = exam.starts_at + timedelta(minutes=exam.duration_minutes)
            if exam.ends_at:
                shared_deadline = min(shared_deadline, exam.ends_at)
            if now >= shared_deadline:
                raise ValidationError("مهلت شرکت در این آزمون به پایان رسیده است.")
        else:
            shared_deadline = None
            if exam.ends_at and now >= exam.ends_at:
                raise ValidationError("مهلت شروع این آزمون به پایان رسیده است.")
    if exam.requires_purchase:
        from apps.payments.models import PurchasedExamAccess
        from apps.subscriptions.models import UserSubscription
        has_exam_access = PurchasedExamAccess.objects.filter(user=user, exam=exam).exists()
        has_active_subscription = UserSubscription.objects.filter(
            user=user, status=UserSubscription.Status.ACTIVE,
            starts_at__lte=now, ends_at__gt=now
        ).exists()
        if not (has_exam_access or has_active_subscription):
            raise ValidationError("برای شرکت در این آزمون باید خرید انجام دهید یا اشتراک فعال داشته باشید.")
    if not exam.exam_questions.exists():
        raise ValidationError("این آزمون هنوز سؤالی ندارد.")
    if not (user.display_name or "").strip():
        raise ValidationError("برای شروع آزمون ابتدا نام و نام خانوادگی خود را ثبت کنید.")
    started_at = now if is_night else (exam.starts_at if exam.starts_at else now)
    deadline_at = (
        now + timedelta(minutes=exam.duration_minutes)
        if is_night
        else shared_deadline or (now + timedelta(minutes=exam.duration_minutes))
    )
    if not is_night and not exam.starts_at and exam.ends_at:
        deadline_at = min(deadline_at, exam.ends_at)
    attempt = ExamAttempt.objects.create(
        exam=exam, user=user, started_at=started_at, deadline_at=deadline_at,
    )
    items = list(
        exam.exam_questions.select_related("question")
        .prefetch_related("question__options").all()
    )
    rng = random.SystemRandom()
    rng.shuffle(items)
    for position, item in enumerate(items, start=1):
        _build_attempt_question(attempt, item, rng, position)
    return attempt, False


NIGHT_SYNC_GRACE_SECONDS = 60


def _ensure_answer_window_open(attempt, now, allow_night_sync_grace=False):
    # The participant cannot answer after the deadline. The batch endpoint
    # alone may accept a one-minute delivery grace for the local answer journal.
    deadline = attempt.deadline_at
    if (
        allow_night_sync_grace
        and attempt.exam.kind == Exam.Kind.NIGHT
    ):
        deadline += timedelta(seconds=NIGHT_SYNC_GRACE_SECONDS)
    if now >= deadline:
        raise ValidationError("مهلت همگام‌سازی پاسخ‌ها به پایان رسیده است.")


def _save_answer_locked(attempt, question_id, option_id, time_spent_seconds=None, confidence_level=None):
    try:
        question = AttemptQuestion.objects.get(pk=question_id, attempt=attempt)
        option = (
            AttemptOption.objects.get(pk=option_id, attempt_question=question)
            if option_id is not None else None
        )
    except (AttemptQuestion.DoesNotExist, AttemptOption.DoesNotExist):
        raise ValidationError("سؤال یا گزینه انتخاب‌شده متعلق به این آزمون نیست.")

    # Timing-only telemetry must never clear a previously selected answer.
    defaults = {}
    if option_id is not None:
        defaults["selected_option"] = option
    elif not AttemptAnswer.objects.filter(attempt_question=question).exists():
        defaults["selected_option"] = None
    if time_spent_seconds is not None:
        defaults["time_spent_seconds"] = time_spent_seconds
    if confidence_level is not None:
        defaults["confidence_level"] = confidence_level
    answer, _ = AttemptAnswer.objects.update_or_create(
        attempt_question=question, defaults=defaults
    )
    return answer


@transaction.atomic
def save_answer(attempt_id, question_id, option_id, user, time_spent_seconds=None, confidence_level=None):
    attempt = ExamAttempt.objects.select_for_update().get(pk=attempt_id, user=user)
    if attempt.status != ExamAttempt.Status.IN_PROGRESS:
        raise ValidationError("این تلاش آزمون فعال نیست.")
    _ensure_answer_window_open(attempt, timezone.now())
    return _save_answer_locked(
        attempt, question_id, option_id, time_spent_seconds, confidence_level
    )


@transaction.atomic
def save_answers_batch(attempt_id, answers, user):
    attempt = ExamAttempt.objects.select_for_update().get(pk=attempt_id, user=user)
    if attempt.status != ExamAttempt.Status.IN_PROGRESS:
        raise ValidationError("این تلاش آزمون فعال نیست.")
    _ensure_answer_window_open(attempt, timezone.now(), allow_night_sync_grace=True)
    if not answers:
        raise ValidationError("بسته همگام‌سازی پاسخ خالی است.")
    if len(answers) > 100:
        raise ValidationError("تعداد پاسخ‌های ارسالی بیش از حد مجاز است.")
    seen_question_ids = set()
    for item in answers:
        question_id = item["question_id"]
        if question_id in seen_question_ids:
            raise ValidationError("در بسته همگام‌سازی، سؤال تکراری وجود دارد.")
        seen_question_ids.add(question_id)
    for item in answers:
        _save_answer_locked(
            attempt,
            item["question_id"],
            item.get("option_id"),
            item.get("time_spent_seconds"),
            item.get("confidence_level"),
        )
    return len(answers)


@transaction.atomic
def finalize_attempt(attempt_id, user, auto=False):
    attempt = ExamAttempt.objects.select_for_update().get(pk=attempt_id, user=user)
    if attempt.status != ExamAttempt.Status.IN_PROGRESS:
        return attempt
    now = timezone.now()
    is_night = attempt.exam.kind == Exam.Kind.NIGHT
    if is_night and auto and now < attempt.deadline_at + timedelta(seconds=NIGHT_SYNC_GRACE_SECONDS):
        raise ValidationError("مهلت یک‌دقیقه‌ای همگام‌سازی پاسخ‌ها هنوز تمام نشده است.")
    if not is_night and now < attempt.deadline_at and attempt.exam.starts_at:
        raise ValidationError("تحویل آزمون سراسری پیش از زمان پایان مجاز نیست.")
    # Unscheduled practice exams may be submitted early.
    score = correct = wrong = blank = 0
    for question in attempt.questions.prefetch_related("options", "answer__selected_option"):
        answer = getattr(question, "answer", None)
        selected = answer.selected_option if answer else None
        if selected is None:
            blank += 1
        elif selected.is_correct:
            correct += 1
            score += question.points_correct
        else:
            wrong += 1
            score += question.points_wrong
    attempt.score = score
    attempt.correct_count = correct
    attempt.wrong_count = wrong
    attempt.blank_count = blank
    # Early participant submission is SUBMITTED; a server-side timeout is
    # EXPIRED. Both are finalized results and can be scored by the league.
    attempt.status = (
        ExamAttempt.Status.SUBMITTED
        if now < attempt.deadline_at
        else ExamAttempt.Status.EXPIRED
    )
    attempt.submitted_at = now
    attempt.save(update_fields=["score", "correct_count", "wrong_count", "blank_count", "status", "submitted_at"])
    if attempt.exam.kind == Exam.Kind.NIGHT and attempt.exam.counts_for_league:
        from apps.league.services import record_attempt_score
        record_attempt_score(attempt.pk)
    # Only a participant-submitted result creates an in-app notification.
    # Server-expired attempts are finalized silently in the background.
    if attempt.status == ExamAttempt.Status.SUBMITTED:
        from apps.notifications.models import Notification
        from apps.notifications.services import create_notification
        create_notification(
            recipient=attempt.user,
            kind=Notification.Kind.EXAM_RESULT,
            title="نتیجه آزمون ثبت شد",
            body=f"آزمون «{attempt.exam.title}» به پایان رسید؛ امتیاز شما: {attempt.score}.",
            data={
                "attempt_id": str(attempt.pk), "exam_id": str(attempt.exam_id),
                "score": attempt.score, "correct_count": attempt.correct_count,
                "wrong_count": attempt.wrong_count, "blank_count": attempt.blank_count,
            },
        )
    return attempt



@transaction.atomic
def publish_exam(exam_id):
    exam = Exam.objects.select_for_update().get(pk=exam_id)
    if exam.status != Exam.Status.DRAFT:
        raise ValidationError("فقط آزمون پیش‌نویس قابل انتشار است.")
    if exam.counts_for_league and exam.kind != Exam.Kind.NIGHT:
        raise ValidationError("فقط آزمون شبانه می‌تواند در رتبه‌بندی لیگ اثر بگذارد.")
    if exam.kind == Exam.Kind.NIGHT:
        if not exam.counts_for_league:
            raise ValidationError("آزمون شبانه رسمی باید در رتبه‌بندی لیگ محاسبه شود.")
        if exam.requires_purchase or exam.price_irr != 0:
            raise ValidationError("آزمون شبانه باید کاملاً رایگان باشد.")
    items = list(exam.exam_questions.select_related("question").prefetch_related("question__options"))
    if exam.kind == Exam.Kind.NIGHT:
        question_ids = [item.question_id for item in items]
        # Serialize publication of overlapping source questions to prevent
        # concurrent admins from publishing the same question in two night exams.
        from apps.questions.models import Question
        list(
            Question.objects.select_for_update()
            .filter(pk__in=question_ids)
            .order_by("pk")
            .values_list("pk", flat=True)
        )
        reused = ExamQuestion.objects.filter(
            question_id__in=question_ids,
            exam__kind=Exam.Kind.NIGHT,
            exam__status__in=[Exam.Status.PUBLISHED, Exam.Status.ARCHIVED],
        ).exclude(exam=exam).exists()
        if reused:
            raise ValidationError("سؤال استفاده‌شده در آزمون شبانه منتشرشده، دوباره قابل انتشار نیست.")
    if not items:
        raise ValidationError("برای انتشار، آزمون باید حداقل یک سؤال داشته باشد.")

    for item in items:
        if exam.kind == Exam.Kind.NIGHT:
            if item.question.status == item.question.Status.REJECTED:
                raise ValidationError("سؤال ردشده قابل استفاده در آزمون شبانه نیست.")
        elif item.question.status != item.question.Status.PUBLISHED:
            raise ValidationError("همه سؤال‌های آزمون باید منتشرشده باشند.")
        if item.question.options.count() != 4 or item.question.options.filter(is_correct=True).count() != 1:
            raise ValidationError("هر سؤال باید چهار گزینه و دقیقاً یک پاسخ صحیح داشته باشد.")
    exam.status = Exam.Status.PUBLISHED
    exam.save(update_fields=["status"])
    return exam

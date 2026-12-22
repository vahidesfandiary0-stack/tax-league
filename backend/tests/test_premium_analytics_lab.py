from datetime import timedelta
import uuid

import pytest
from django.utils import timezone
from rest_framework.test import APIClient

from apps.accounts.models import User
from apps.exams.models import (
    AttemptAnswer, AttemptOption, AttemptQuestion, Exam, ExamAttempt,
)
from apps.payments.models import PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription


@pytest.mark.django_db
def test_analytics_lab_is_available_without_active_subscription():
    user = User.objects.create_user(phone_number="09120000201")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.get("/api/v1/exams/analytics/lab/")

    assert response.status_code == 200
    assert response.data["metrics"]["total_attempts"] == 0


@pytest.mark.django_db
def test_analytics_lab_returns_only_requesting_users_real_attempt_data():
    user = User.objects.create_user(phone_number="09120000202")
    plan = SubscriptionPlan.objects.create(
        title="اشتراک ماهانه",
        period=SubscriptionPlan.Period.MONTHLY,
        duration_days=30,
        price_irr=1_990_000,
    )
    order = PaymentOrder.objects.create(
        user=user,
        product_type=PaymentOrder.ProductType.SUBSCRIPTION,
        plan=plan,
        amount_irr=plan.price_irr,
        status=PaymentOrder.Status.APPROVED,
    )
    now = timezone.now()
    UserSubscription.objects.create(
        user=user,
        plan=plan,
        starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(days=30),
        status=UserSubscription.Status.ACTIVE,
        source_order=order,
    )
    exam = Exam.objects.create(title="آزمون تحلیل", kind=Exam.Kind.DAILY)
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=12),
        deadline_at=now + timedelta(minutes=18),
        submitted_at=now,
        score=17,
        correct_count=2,
        wrong_count=1,
        blank_count=1,
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال نمونه",
        subject="direct_tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="پاسخ",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=question, selected_option=option,
        time_spent_seconds=42, confidence_level=4,
    )

    # Build enough real timing history to compare one topic with this user's
    # own baseline; no external or assumed "ideal" speed is used.
    for position, seconds in enumerate((20, 20, 20, 20), start=5):
        timed_question = AttemptQuestion.objects.create(
            attempt=attempt,
            source_question_id=uuid.uuid4(),
            position=position,
            prompt=f"سؤال زمان‌دار مالیات مستقیم {position}",
            subject="direct_tax",
        )
        timed_option = AttemptOption.objects.create(
            attempt_question=timed_question,
            source_option_id=position,
            position=1,
            text="گزینه",
            is_correct=True,
        )
        AttemptAnswer.objects.create(
            attempt_question=timed_question,
            selected_option=timed_option,
            time_spent_seconds=seconds,
        )

    timed_vat_question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=9,
        prompt="سؤال زمان‌دار ارزش افزوده",
        subject="vat",
    )
    timed_vat_option = AttemptOption.objects.create(
        attempt_question=timed_vat_question,
        source_option_id=9,
        position=1,
        text="گزینه",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=timed_vat_question,
        selected_option=timed_vat_option,
        time_spent_seconds=100,
    )

    # A topic with at least three observed wrong answers is surfaced as a
    # descriptive weakness, without inventing the cause of those errors.
    for position in range(2, 5):
        weak_question = AttemptQuestion.objects.create(
            attempt=attempt,
            source_question_id=uuid.uuid4(),
            position=position,
            prompt=f"سؤال مالیات بر ارزش افزوده {position}",
            subject="vat",
        )
        wrong_option = AttemptOption.objects.create(
            attempt_question=weak_question,
            source_option_id=position,
            position=1,
            text="گزینه نادرست",
            is_correct=False,
        )
        AttemptAnswer.objects.create(
            attempt_question=weak_question,
            selected_option=wrong_option,
        )

    # Another user's stronger attempt must never leak into this report.
    other_user = User.objects.create_user(phone_number="09120000999")
    other_attempt = ExamAttempt.objects.create(
        exam=exam,
        user=other_user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5),
        deadline_at=now + timedelta(minutes=25),
        submitted_at=now,
        score=999,
        correct_count=99,
        wrong_count=0,
        blank_count=0,
    )
    AttemptQuestion.objects.create(
        attempt=other_attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال کاربر دیگر",
        subject="indirect_tax",
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/exams/analytics/lab/")

    assert response.status_code == 200
    assert response.data["sample_size"] == 1
    assert response.data["data_sufficiency"] == "insufficient"
    assert response.data["metrics"]["correct"] == 2
    assert response.data["metrics"]["wrong"] == 1
    assert response.data["metrics"]["blank"] == 1
    assert {row["subject"] for row in response.data["subject_heatmap"]} == {"direct_tax", "vat"}
    timed_topic = next(row for row in response.data["subject_heatmap"] if row["subject"] == "direct_tax")
    untimed_topic = next(row for row in response.data["subject_heatmap"] if row["subject"] == "vat")
    assert timed_topic["average_time_seconds"] == 24.4
    assert timed_topic["timed_question_count"] == 5
    assert timed_topic["personal_timing_comparison"]["status"] == "below_personal_average"
    assert timed_topic["personal_timing_comparison"]["overall_timed_answers"] == 6
    assert untimed_topic["average_time_seconds"] == 100
    assert untimed_topic["timed_question_count"] == 1
    assert untimed_topic["personal_timing_comparison"]["status"] == "insufficient_data"
    assert response.data["topic_diagnosis"]["minimum_answers_per_subject"] == 3
    assert response.data["topic_diagnosis"]["weaknesses"][0]["subject"] == "vat"
    assert response.data["personal_roadmap"]["items"][0]["basis"] == "low_observed_accuracy"
    assert response.data["readiness_forecast"]["estimate"] is None
    assert response.data["readiness_forecast"]["status"] == "not_available"
    assert response.data["league_score_impact"] is False
    assert response.data["metrics"]["average_question_time_seconds"] == 37
    assert response.data["confidence_calibration"]["4"]["correct"] == 1
    assert any("سوابق قدیمی فاقد این اطلاعات هستند" in item for item in response.data["limitations"])


@pytest.mark.django_db
def test_answer_api_persists_analytics_signals_without_changing_exam_score():
    user = User.objects.create_user(phone_number="09120000203")
    exam = Exam.objects.create(title="آزمون ثبت داده", kind=Exam.Kind.DAILY)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.IN_PROGRESS,
        started_at=now,
        deadline_at=now + timedelta(minutes=30),
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال ثبت داده",
        subject="direct_tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه",
        is_correct=True,
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        f"/api/v1/exams/attempts/{attempt.pk}/answers/",
        {
            "question_id": question.pk,
            "option_id": option.pk,
            "time_spent_seconds": 37,
            "confidence_level": 5,
        },
        format="json",
    )

    assert response.status_code == 200
    answer = AttemptAnswer.objects.get(attempt_question=question)
    attempt.refresh_from_db()
    assert answer.time_spent_seconds == 37
    assert answer.confidence_level == 5
    assert attempt.score is None
    assert attempt.correct_count == 0


@pytest.mark.django_db
def test_answer_api_records_time_for_unanswered_question():
    user = User.objects.create_user(phone_number="09120000204")
    exam = Exam.objects.create(title="آزمون زمان سؤال نزده", kind=Exam.Kind.DAILY)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.IN_PROGRESS,
        started_at=now,
        deadline_at=now + timedelta(minutes=30),
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال بدون پاسخ",
        subject="direct_tax",
    )
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        f"/api/v1/exams/attempts/{attempt.pk}/answers/",
        {
            "question_id": question.pk,
            "option_id": None,
            "time_spent_seconds": 55,
        },
        format="json",
    )

    assert response.status_code == 200
    answer = AttemptAnswer.objects.get(attempt_question=question)
    assert answer.selected_option is None
    assert answer.time_spent_seconds == 55

@pytest.mark.django_db
def test_timing_only_telemetry_does_not_clear_existing_answer():
    user = User.objects.create_user(phone_number="09120000205")
    exam = Exam.objects.create(title="آزمون حفظ پاسخ", kind=Exam.Kind.DAILY)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.IN_PROGRESS,
        started_at=now,
        deadline_at=now + timedelta(minutes=30),
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال دارای پاسخ",
        subject="direct_tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه انتخاب‌شده",
        is_correct=True,
    )
    client = APIClient()
    client.force_authenticate(user=user)
    url = f"/api/v1/exams/attempts/{attempt.pk}/answers/"

    selected_response = client.post(
        url,
        {"question_id": question.pk, "option_id": option.pk},
        format="json",
    )
    assert selected_response.status_code == 200

    telemetry_response = client.post(
        url,
        {"question_id": question.pk, "option_id": None, "time_spent_seconds": 19},
        format="json",
    )

    assert telemetry_response.status_code == 200
    answer = AttemptAnswer.objects.get(attempt_question=question)
    assert answer.selected_option_id == option.pk
    assert answer.time_spent_seconds == 19


@pytest.mark.django_db
def test_analytics_lab_includes_clear_question_level_trap_and_option_analysis():
    user = User.objects.create_user(phone_number="09120000219")
    plan = SubscriptionPlan.objects.create(
        title="اشتراک آزمایشگاه",
        period=SubscriptionPlan.Period.MONTHLY,
        duration_days=30,
        price_irr=1_990_000,
    )
    order = PaymentOrder.objects.create(
        user=user,
        product_type=PaymentOrder.ProductType.SUBSCRIPTION,
        plan=plan,
        amount_irr=plan.price_irr,
        status=PaymentOrder.Status.APPROVED,
    )
    now = timezone.now()
    UserSubscription.objects.create(
        user=user,
        plan=plan,
        starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(days=30),
        status=UserSubscription.Status.ACTIVE,
        source_order=order,
    )
    exam = Exam.objects.create(title="آزمون تله‌های مالیاتی", kind=Exam.Kind.DAILY)
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5),
        deadline_at=now + timedelta(minutes=25),
        submitted_at=now,
        score=7,
        correct_count=0,
        wrong_count=1,
    )
    option_texts = ["گزینه الف", "گزینه ب", "گزینه پ", "گزینه ت"]
    premium = {
        "is_ready": True,
        "trap_analysis": "تله سؤال، نادیده گرفتن شرط زمانی اجرای حکم است.",
        "solving_technique": "ابتدا تاریخ رویداد را مشخص کنید و سپس حکم معتبر همان تاریخ را اعمال کنید.",
        "option_analysis": "هر گزینه را با شرط زمانی و استثنای قانونی تطبیق دهید.",
        "golden_points": "تاریخ وقوع رویداد بر انتخاب مقرره حاکم اثر دارد.",
        "fast_solution": "تاریخ رویداد، بازه اعتبار و استثنا را به همین ترتیب کنترل کنید.",
        "similar_exercise": "یک پرونده با تاریخ وقوع متفاوت حل کنید و مقرره حاکم را تعیین کنید.",
        "learning_summary": "پیش از محاسبه، تاریخ و دامنه اجرای حکم را احراز کنید.",
        "option_analyses": [
            {"option_text": text, "analysis": f"تحلیل آموزشی {text}: انطباق این گزینه با شرط قانونی را بررسی کنید."}
            for text in option_texts
        ],
    }
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="در این پرونده کدام حکم با توجه به تاریخ رویداد اجرا می‌شود؟",
        explanation="پاسخ باید با تاریخ وقوع رویداد و مقرره لازم‌الاجرا در همان تاریخ سنجیده شود.",
        source_reference="ماده قانونی فرضی برای آزمون نرم‌افزاری",
        premium_analysis=premium,
        subject="direct_tax",
    )
    options = []
    for position, text in enumerate(option_texts, start=1):
        options.append(AttemptOption.objects.create(
            attempt_question=question,
            source_option_id=position,
            position=position,
            text=text,
            is_correct=(position == 2),
        ))
    AttemptAnswer.objects.create(
        attempt_question=question,
        selected_option=options[0],
        time_spent_seconds=51,
        confidence_level=5,
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/exams/analytics/lab/")

    assert response.status_code == 200
    insight = response.data["question_insights"][0]
    assert insight["response_status"] == "incorrect"
    assert insight["selected_option_text"] == "گزینه الف"
    assert insight["correct_option_text"] == "گزینه ب"
    assert insight["premium_analysis_available"] is True
    assert "شرط زمانی" in insight["premium_analysis"]["trap_analysis"]
    assert insight["options"][0]["analysis"].startswith("تحلیل آموزشی")
    assert insight["premium_analysis"]["fast_solution"].startswith("تاریخ رویداد")

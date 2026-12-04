from datetime import timedelta
import random
import uuid

import pytest
from django.utils import timezone
from django.test import override_settings

from apps.accounts.models import User
from apps.exams.models import (
    AttemptAnswer,
    AttemptOption,
    AttemptQuestion,
    Exam,
    ExamQuestion,
    ExamAttempt,
)
from apps.exams.serializers import AttemptSerializer, ResultSerializer, premium_analysis_is_publishable
from apps.questions.admin import is_premium_content_owner, premium_option_analysis_issue
from apps.questions.models import Question, QuestionOption
from apps.payments.models import PaymentOrder
from apps.subscriptions.models import SubscriptionPlan, UserSubscription


@pytest.mark.django_db
def test_premium_analysis_is_not_exposed_in_active_attempt_payload():
    user = User.objects.create_user(phone_number="09120000101")
    exam = Exam.objects.create(title="آزمون آزمایشی", kind=Exam.Kind.DAILY)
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
        prompt="صورت سؤال",
        explanation="توضیح پاسخ",
        source_reference="منبع آزمون",
        premium_analysis={"trap": "تحلیل محرمانه"},
        subject="tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه اول",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=question,
        selected_option=option,
        time_spent_seconds=28,
        confidence_level=3,
    )

    payload = AttemptSerializer(attempt).data
    item = payload["questions"][0]
    assert item["time_spent_seconds"] == 28
    assert item["confidence_level"] == 3
    assert "premium_analysis" not in item
    assert "source_reference" not in item
    assert "is_correct" not in item["options"][0]


@pytest.mark.django_db
def test_finished_result_hides_premium_analysis_without_active_subscription():
    user = User.objects.create_user(phone_number="09120000102")
    exam = Exam.objects.create(title="آزمون نتیجه", kind=Exam.Kind.DAILY)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=20),
        deadline_at=now + timedelta(minutes=10),
        submitted_at=now,
        score=10,
        correct_count=1,
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="صورت سؤال",
        explanation="توضیح عمومی پاسخ",
        source_reference="ماده قانونی",
        premium_analysis={
            "trap": "تحلیل اختصاصی",
            "option_analyses": [{"option_text": "گزینه اول", "analysis": "تحلیل گزینه"}],
        },
        subject="tax",
    )
    correct = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه اول",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=question,
        selected_option=correct,
    )

    payload = ResultSerializer(attempt).data
    review = payload["question_reviews"][0]
    assert review["explanation"] == "توضیح عمومی پاسخ"
    assert review["source_reference"] == "ماده قانونی"
    assert "premium_analysis" not in review
    assert "premium_analysis" not in review["options"][0]
    assert "personal_analysis" not in review


@pytest.mark.django_db
@pytest.mark.parametrize("ready_marker, expected_visible", [(True, True), (False, False), (None, False)])
def test_finished_result_requires_explicit_premium_approval_for_active_subscriber(ready_marker, expected_visible):
    user = User.objects.create_user(phone_number="09120000103")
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
    exam = Exam.objects.create(title="آزمون مشترک", kind=Exam.Kind.DAILY)
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=20),
        deadline_at=now + timedelta(minutes=10),
        submitted_at=now,
        score=10,
        correct_count=1,
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="صورت سؤال",
        explanation="توضیح عمومی",
        source_reference="منبع",
        premium_analysis={
            **({"is_ready": ready_marker} if ready_marker is not None else {}),
            "trap": "دام محاسباتی",
            "trap_analysis": "تحلیل تله",
            "solving_technique": "تکنیک حل",
            "option_analysis": "تحلیل چهار گزینه",
            "golden_points": "نکات طلایی",
            "fast_solution": "روش سریع",
            "similar_exercise": "تمرین مشابه",
            "learning_summary": "جمع‌بندی",
            "option_analyses": [
                {"option_text": "گزینه الف", "analysis": "چرا گزینه غلط است"},
                {"option_text": "گزینه ب", "analysis": "چرا گزینه صحیح است"},
                {"option_text": "گزینه پ", "analysis": "علت انحراف گزینه"},
                {"option_text": "گزینه ت", "analysis": "علت انحراف گزینه"},
            ],
        },
        subject="tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه الف",
        is_correct=False,
    )
    for position, option_text in enumerate(("گزینه ب", "گزینه پ", "گزینه ت"), start=2):
        AttemptOption.objects.create(
            attempt_question=question,
            source_option_id=position,
            position=position,
            text=option_text,
            is_correct=(position == 2),
        )
    AttemptAnswer.objects.create(
        attempt_question=question,
        selected_option=option,
        time_spent_seconds=46,
        confidence_level=5,
    )

    payload = ResultSerializer(attempt).data
    review = payload["question_reviews"][0]
    if expected_visible:
        assert review["personal_analysis"]["response_status"] == "incorrect"
        assert review["personal_analysis"]["selected_option_id"] == option.pk
        assert review["personal_analysis"]["time_spent_seconds"] == 46
        assert review["personal_analysis"]["confidence_level"] == 5
        assert review["personal_analysis"]["confidence_signal"] == "high_confidence_incorrect"
        assert review["premium_analysis"]["trap"] == "دام محاسباتی"
        assert review["options"][0]["premium_analysis"] == "چرا گزینه غلط است"
    else:
        assert "premium_analysis" not in review
        assert "premium_analysis" not in review["options"][0]


@pytest.mark.django_db
def test_premium_content_approval_requires_allowlisted_superuser():
    owner = User.objects.create_user(phone_number="09120000104")
    owner.is_staff = True
    owner.is_superuser = True
    owner.save(update_fields=["is_staff", "is_superuser"])

    other_admin = User.objects.create_user(phone_number="09120000105")
    other_admin.is_staff = True
    other_admin.is_superuser = True
    other_admin.save(update_fields=["is_staff", "is_superuser"])

    with override_settings(QUESTION_PREMIUM_OWNER_IDS=(owner.pk,)):
        assert is_premium_content_owner(owner) is True
        assert is_premium_content_owner(other_admin) is False



@pytest.mark.django_db
def test_question_speed_compares_only_with_prior_personal_topic_history():
    user = User.objects.create_user(phone_number="09120000106")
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
        starts_at=now - timedelta(days=1),
        ends_at=now + timedelta(days=30),
        status=UserSubscription.Status.ACTIVE,
        source_order=order,
    )

    exam = Exam.objects.create(title="آزمون سابقه سرعت", kind=Exam.Kind.DAILY)
    prior_attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(days=2),
        deadline_at=now - timedelta(days=1),
        submitted_at=now - timedelta(days=1),
        score=10,
        correct_count=5,
    )
    for position, seconds in enumerate((20, 30, 40, 50, 60), start=1):
        prior_question = AttemptQuestion.objects.create(
            attempt=prior_attempt,
            source_question_id=uuid.uuid4(),
            position=position,
            prompt=f"سؤال سابق {position}",
            subject="direct_tax",
        )
        prior_option = AttemptOption.objects.create(
            attempt_question=prior_question,
            source_option_id=position,
            position=1,
            text="گزینه",
            is_correct=True,
        )
        AttemptAnswer.objects.create(
            attempt_question=prior_question,
            selected_option=prior_option,
            time_spent_seconds=seconds,
        )

    current_attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5),
        deadline_at=now + timedelta(minutes=25),
        submitted_at=now,
        score=2,
        correct_count=1,
    )
    current_question = AttemptQuestion.objects.create(
        attempt=current_attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال جدید",
        subject="direct_tax",
    )
    current_option = AttemptOption.objects.create(
        attempt_question=current_question,
        source_option_id=10,
        position=1,
        text="گزینه",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=current_question,
        selected_option=current_option,
        time_spent_seconds=60,
    )

    review = ResultSerializer(current_attempt).data["question_reviews"][0]
    speed = review["personal_analysis"]["historical_topic_timing"]
    assert speed["status"] == "above_personal_average"
    assert speed["prior_timed_answers"] == 5
    assert speed["prior_average_seconds"] == 40
    assert speed["difference_percent"] == 50


@pytest.mark.django_db
def test_question_speed_does_not_create_target_without_five_prior_answers():
    user = User.objects.create_user(phone_number="09120000107")
    plan = SubscriptionPlan.objects.create(
        title="اشتراک سابقه سرعت",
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
    exam = Exam.objects.create(title="آزمون داده ناکافی", kind=Exam.Kind.DAILY)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5),
        deadline_at=now + timedelta(minutes=25),
        submitted_at=now,
        score=1,
        correct_count=1,
    )
    question = AttemptQuestion.objects.create(
        attempt=attempt,
        source_question_id=uuid.uuid4(),
        position=1,
        prompt="سؤال بدون سابقه",
        subject="direct_tax",
    )
    option = AttemptOption.objects.create(
        attempt_question=question,
        source_option_id=1,
        position=1,
        text="گزینه",
        is_correct=True,
    )
    AttemptAnswer.objects.create(
        attempt_question=question,
        selected_option=option,
        time_spent_seconds=35,
    )

    review = ResultSerializer(attempt).data["question_reviews"][0]
    speed = review["personal_analysis"]["historical_topic_timing"]
    assert speed["status"] == "insufficient_data"
    assert speed["prior_timed_answers"] == 0
    assert "prior_average_seconds" not in speed


def test_variant_premium_analysis_renders_all_option_texts_and_explanations():
    from apps.exams.services import _render_premium_analysis

    source = {
        "is_ready": True,
        "trap_analysis": "اگر مبلغ {amount} باشد، دام را بررسی کن.",
        "option_analyses": [
            {"option_text": "مبلغ {amount}", "analysis": "محاسبه با {amount}"},
            {"option_text": "نصف {amount}", "analysis": "نصف مبلغ {amount}"},
        ],
    }
    rendered = _render_premium_analysis(source, {"amount": 240})
    assert rendered["is_ready"] is True
    assert rendered["trap_analysis"] == "اگر مبلغ 240 باشد، دام را بررسی کن."
    assert rendered["option_analyses"] == [
        {"option_text": "مبلغ 240", "analysis": "محاسبه با 240"},
        {"option_text": "نصف 240", "analysis": "نصف مبلغ 240"},
    ]
    assert source["option_analyses"][0]["option_text"] == "مبلغ {amount}"


def test_variant_premium_analysis_fails_closed_when_placeholder_is_missing():
    from apps.exams.services import _render_premium_analysis

    source = {
        "is_ready": True,
        "trap_analysis": "مبلغ {missing} را بررسی کن.",
        "option_analyses": [],
    }
    rendered = _render_premium_analysis(source, {"amount": 240})
    assert rendered["is_ready"] is False
    assert rendered["trap_analysis"] == "مبلغ {missing} را بررسی کن."


@pytest.mark.django_db
def test_unresolved_variant_premium_placeholders_are_never_exposed_in_result():
    from apps.exams.services import _render_premium_analysis

    user = User.objects.create_user(phone_number="09120000112")
    plan = SubscriptionPlan.objects.create(
        title="اشتراک کنترل رندر", period=SubscriptionPlan.Period.MONTHLY,
        duration_days=30, price_irr=1_990_000,
    )
    order = PaymentOrder.objects.create(
        user=user, product_type=PaymentOrder.ProductType.SUBSCRIPTION,
        plan=plan, amount_irr=plan.price_irr, status=PaymentOrder.Status.APPROVED,
    )
    now = timezone.now()
    UserSubscription.objects.create(
        user=user, plan=plan, starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(days=30), status=UserSubscription.Status.ACTIVE,
        source_order=order,
    )
    exam = Exam.objects.create(title="آزمون نتیجه با قالب ناقص", kind=Exam.Kind.NIGHT, counts_for_league=True)
    attempt = ExamAttempt.objects.create(
        exam=exam, user=user, status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5), deadline_at=now - timedelta(minutes=1),
        submitted_at=now, score=0,
    )
    premium = _render_premium_analysis({
        "is_ready": True,
        "trap_analysis": "مبلغ {undefined} را کنترل کنید.",
        "solving_technique": "روش حل",
        "option_analysis": "تحلیل گزینه",
        "golden_points": "نکته",
        "fast_solution": "روش سریع",
        "similar_exercise": "تمرین",
        "learning_summary": "جمع‌بندی",
        "option_analyses": [],
    }, {"amount": 350})
    question = AttemptQuestion.objects.create(
        attempt=attempt, source_question_id=uuid.uuid4(), position=1,
        prompt="صورت سؤال", explanation="توضیح عمومی",
        source_reference="ماده قانونی", premium_analysis=premium, subject="tax",
    )
    for position, text in enumerate(("الف", "ب", "پ", "ت"), start=1):
        AttemptOption.objects.create(
            attempt_question=question, source_option_id=position,
            position=position, text=text, is_correct=(position == 1),
        )

    review = ResultSerializer(attempt).data["question_reviews"][0]
    assert "premium_analysis" not in review
    assert all("premium_analysis" not in option for option in review["options"])


@pytest.mark.django_db
def test_attempt_variant_snapshot_keeps_premium_analysis_aligned_with_rendered_options():
    from apps.exams.services import _build_attempt_question

    author = User.objects.create_user(phone_number="09120000110")
    amount = 240
    option_templates = [
        "پرداخت {amount} ریال",
        "پرداخت {amount} تومان",
        "نصف مبلغ {amount}",
        "دو برابر مبلغ {amount}",
    ]
    premium = {
        "is_ready": True,
        "trap_analysis": "به تفاوت ریال و تومان در مبلغ {amount} توجه کنید.",
        "solving_technique": "ابتدا مبلغ {amount} را هم‌واحد کنید.",
        "option_analysis": "هر چهار گزینه را از نظر واحد بررسی کنید.",
        "golden_points": "مبلغ مبنا {amount} است.",
        "fast_solution": "واحد را پیش از محاسبه تبدیل کنید.",
        "similar_exercise": "همین مسئله را با مبلغ {amount} حل کنید.",
        "learning_summary": "مبنای محاسبه {amount} است.",
        "option_analyses": [
            {"option_text": template, "analysis": f"تحلیل گزینه بر پایه {amount}: {template}"}
            for template in option_templates
        ],
    }
    question = Question.objects.create(
        author=author,
        subject=Question.Subject.DIRECT_TAX,
        prompt="مبلغ {amount} را بررسی کنید.",
        variant_config={"variables": {"amount": {"min": amount, "max": amount, "step": 1}}},
        explanation="پاسخ با مبلغ {amount} محاسبه می‌شود.",
        source_reference="ماده قانونی نمونه",
        premium_analysis=premium,
    )
    for position, option_text in enumerate(option_templates, start=1):
        QuestionOption.objects.create(
            question=question,
            position=position,
            text=option_text,
            is_correct=(position == 1),
        )
    exam = Exam.objects.create(title="آزمون متغیر", kind=Exam.Kind.NIGHT, counts_for_league=True)
    now = timezone.now()
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=author,
        started_at=now,
        deadline_at=now + timedelta(minutes=20),
    )
    item = ExamQuestion.objects.create(exam=exam, question=question, position=1)

    snapshot = _build_attempt_question(attempt, item, random.Random(7), 1)
    actual_options = {option.text for option in snapshot.options.all()}
    analyzed_options = {
        row["option_text"] for row in snapshot.premium_analysis["option_analyses"]
    }
    assert actual_options == {
        template.format(amount=amount) for template in option_templates
    }
    assert analyzed_options == actual_options
    assert premium_analysis_is_publishable(snapshot) is True
    assert snapshot.prompt == f"مبلغ {amount} را بررسی کنید."
    assert snapshot.explanation == f"پاسخ با مبلغ {amount} محاسبه می‌شود."


@pytest.mark.django_db
def test_subscriber_result_exposes_only_matching_rendered_variant_option_analyses():
    from apps.exams.services import _build_attempt_question

    user = User.objects.create_user(phone_number="09120000111")
    plan = SubscriptionPlan.objects.create(
        title="اشتراک تحلیل", period=SubscriptionPlan.Period.MONTHLY,
        duration_days=30, price_irr=1_990_000,
    )
    order = PaymentOrder.objects.create(
        user=user, product_type=PaymentOrder.ProductType.SUBSCRIPTION,
        plan=plan, amount_irr=plan.price_irr, status=PaymentOrder.Status.APPROVED,
    )
    now = timezone.now()
    UserSubscription.objects.create(
        user=user, plan=plan, starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(days=30), status=UserSubscription.Status.ACTIVE,
        source_order=order,
    )

    amount = 350
    templates = [
        "مبلغ {amount} ریال",
        "مبلغ {amount} تومان",
        "نصف مبلغ {amount}",
        "دو برابر مبلغ {amount}",
    ]
    premium = {
        "is_ready": True,
        "trap_analysis": "واحد مبلغ {amount} را کنترل کنید.",
        "solving_technique": "ابتدا مبلغ {amount} را هم‌واحد کنید.",
        "option_analysis": "چهار گزینه را مقایسه کنید.",
        "golden_points": "مبلغ پایه {amount} است.",
        "fast_solution": "واحد را پیش از محاسبه تبدیل کنید.",
        "similar_exercise": "با مبلغ {amount} دوباره حل کنید.",
        "learning_summary": "مبنای تحلیل {amount} است.",
        "option_analyses": [
            {"option_text": text, "analysis": f"تحلیل {text}"}
            for text in templates
        ],
    }
    source_question = Question.objects.create(
        author=user, subject=Question.Subject.DIRECT_TAX,
        prompt="مبلغ {amount} را محاسبه کنید.",
        variant_config={"variables": {"amount": {"min": amount, "max": amount, "step": 1}}},
        explanation="پاسخ با مبلغ {amount} به دست می‌آید.",
        source_reference="ماده قانونی نمونه", premium_analysis=premium,
    )
    for position, text in enumerate(templates, start=1):
        QuestionOption.objects.create(
            question=source_question, position=position, text=text,
            is_correct=(position == 1),
        )

    exam = Exam.objects.create(title="نتیجه سؤال متغیر", kind=Exam.Kind.NIGHT, counts_for_league=True)
    attempt = ExamAttempt.objects.create(
        exam=exam, user=user, status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=5), deadline_at=now - timedelta(minutes=1),
        submitted_at=now, score=10, correct_count=1,
    )
    exam_item = ExamQuestion.objects.create(exam=exam, question=source_question, position=1)
    snapshot = _build_attempt_question(attempt, exam_item, random.Random(12), 1)
    selected = snapshot.options.get(is_correct=True)
    AttemptAnswer.objects.create(attempt_question=snapshot, selected_option=selected)

    review = ResultSerializer(attempt).data["question_reviews"][0]
    rendered_texts = {row["text"] for row in review["options"]}
    option_analyses = {
        row["text"]: row.get("premium_analysis") for row in review["options"]
    }
    assert rendered_texts == {text.format(amount=amount) for text in templates}
    assert all(option_analyses[text] == f"تحلیل {text}" for text in rendered_texts)
    assert review["premium_analysis"]["trap_analysis"] == "واحد مبلغ 350 را کنترل کنید."


@pytest.mark.django_db
def test_premium_ready_requires_exact_analysis_for_each_real_option():
    author = User.objects.create_user(phone_number="09120000108")
    question = Question.objects.create(
        author=author,
        subject=Question.Subject.DIRECT_TAX,
        prompt="صورت سؤال چهارگزینه‌ای",
        explanation="توضیح عمومی پاسخ",
        source_reference="ماده قانونی مرتبط",
    )
    option_texts = ["گزینه الف", "گزینه ب", "گزینه پ", "گزینه ت"]
    for position, option_text in enumerate(option_texts, start=1):
        QuestionOption.objects.create(
            question=question,
            position=position,
            text=option_text,
            is_correct=(position == 1),
        )

    valid_content = {
        "option_analyses": [
            {"option_text": option_text, "analysis": f"تحلیل {option_text}"}
            for option_text in option_texts
        ]
    }
    assert premium_option_analysis_issue(question, valid_content) is None

    question.source_reference = ""
    assert "منبع قانونی" in premium_option_analysis_issue(question, valid_content)
    question.source_reference = "ماده قانونی مرتبط"
    question.explanation = ""
    assert "توضیح عمومی" in premium_option_analysis_issue(question, valid_content)
    question.explanation = "توضیح عمومی پاسخ"

    missing_option = {
        "option_analyses": valid_content["option_analyses"][:-1]
    }
    assert "هر چهار گزینه" in premium_option_analysis_issue(question, missing_option)

    wrong_option = {
        "option_analyses": [
            *valid_content["option_analyses"][:-1],
            {"option_text": "گزینه ساختگی", "analysis": "تحلیل ساختگی"},
        ]
    }
    assert "مطابقت داشته باشد" in premium_option_analysis_issue(question, wrong_option)

    duplicate_option = {
        "option_analyses": [
            *valid_content["option_analyses"][:3],
            {"option_text": "گزینه الف", "analysis": "تحلیل تکراری"},
        ]
    }
    assert "بیش از یک تحلیل" in premium_option_analysis_issue(question, duplicate_option)


@pytest.mark.django_db
def test_premium_option_matching_accepts_unicode_normalization():
    author = User.objects.create_user(phone_number="09120000109")
    question = Question.objects.create(
        author=author,
        subject=Question.Subject.DIRECT_TAX,
        prompt="صورت سؤال نرمال‌سازی",
        explanation="توضیح عمومی پاسخ",
        source_reference="ماده قانونی مرتبط",
    )
    option_texts = ["گزینه الف", "گزینه ب", "گزینه پ", "گزینه ت"]
    for position, option_text in enumerate(option_texts, start=1):
        QuestionOption.objects.create(
            question=question,
            position=position,
            text=option_text,
            is_correct=(position == 1),
        )
    notes = [
        {"option_text": f"  {text}  ", "analysis": "تحلیل معتبر"}
        for text in option_texts
    ]
    assert premium_option_analysis_issue(question, {"option_analyses": notes}) is None

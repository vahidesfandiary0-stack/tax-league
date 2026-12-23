from datetime import timedelta

import pytest
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APIClient

from apps.questions.models import Question, QuestionOption


def make_published_question(user, prompt, *, valid_from=None, valid_until=None):
    question = Question.objects.create(
        subject=Question.Subject.DIRECT_TAX,
        prompt=prompt,
        author=user,
        valid_from=valid_from,
        valid_until=valid_until,
        source_reference="منبع آزمون معتبر",
        explanation="توضیح پاسخ",
    )
    correct = QuestionOption.objects.create(
        question=question, position=1, text="گزینه صحیح", is_correct=True
    )
    incorrect = QuestionOption.objects.create(
        question=question, position=2, text="گزینه نادرست", is_correct=False
    )
    Question.objects.filter(pk=question.pk).update(status=Question.Status.PUBLISHED)
    return question, correct, incorrect


@pytest.mark.django_db
def test_game_question_endpoint_requires_authentication():
    response = APIClient().get("/api/v1/questions/games/quiz/")
    assert response.status_code == 401


@pytest.mark.django_db
def test_game_question_endpoint_never_exposes_answer_or_explanation_before_submission():
    user = get_user_model().objects.create_user(
        phone_number="09120000081", display_name="کاربر بازی"
    )
    today = timezone.localdate()
    valid, correct, incorrect = make_published_question(
        user, "سؤال منتشرشده معتبر", valid_from=today - timedelta(days=1),
        valid_until=today + timedelta(days=1),
    )
    make_published_question(
        user, "سؤال منقضی‌شده",
        valid_until=today - timedelta(days=1),
    )
    Question.objects.create(
        subject=Question.Subject.DIRECT_TAX,
        prompt="سؤال پیش‌نویس",
        author=user,
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/questions/games/quiz/?limit=50")

    assert response.status_code == 200
    assert len(response.data) == 1
    item = response.data[0]
    assert item["id"] == str(valid.pk)
    assert "explanation" not in item
    assert item["source_reference"] == "منبع آزمون معتبر"
    assert len(item["options"]) == 2
    assert all("is_correct" not in option for option in item["options"])
    assert all("is_correct" not in option for option in response.data[0]["options"])


@pytest.mark.django_db
def test_game_answer_endpoint_returns_correctness_and_learning_content_after_submission():
    user = get_user_model().objects.create_user(
        phone_number="09120000082", display_name="کاربر بازی"
    )
    question, correct, incorrect = make_published_question(user, "سؤال بازی")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        f"/api/v1/questions/games/quiz/{question.pk}/answer/",
        {"option_id": incorrect.pk},
        format="json",
    )

    assert response.status_code == 200
    assert response.data["is_correct"] is False
    assert response.data["correct_option_id"] == correct.pk
    assert response.data["explanation"] == "توضیح پاسخ"
    assert response.data["source_reference"] == "منبع آزمون معتبر"


@pytest.mark.django_db
def test_game_answer_endpoint_rejects_an_option_from_another_question():
    user = get_user_model().objects.create_user(
        phone_number="09120000083", display_name="کاربر بازی"
    )
    question, _, _ = make_published_question(user, "سؤال اول")
    other_question, _, other_option = make_published_question(user, "سؤال دوم")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.post(
        f"/api/v1/questions/games/quiz/{question.pk}/answer/",
        {"option_id": other_option.pk},
        format="json",
    )

    assert response.status_code == 404


@pytest.mark.django_db
def test_public_question_endpoint_still_hides_answer_key():
    user = get_user_model().objects.create_user(
        phone_number="09120000084", display_name="کاربر بازی"
    )
    question, _, _ = make_published_question(user, "سؤال عمومی بدون پاسخ‌نامه")

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get(f"/api/v1/questions/{question.pk}/")

    assert response.status_code == 200
    assert all("is_correct" not in option for option in response.data["options"])

@pytest.mark.django_db
def test_game_question_payload_includes_legal_source_reference():
    user = get_user_model().objects.create_user(
        phone_number="09120000085", display_name="کاربر مستندات"
    )
    question, _, _ = make_published_question(user, "سؤال دارای منبع قانونی")
    client = APIClient()
    client.force_authenticate(user=user)

    response = client.get("/api/v1/questions/games/quiz/")

    assert response.status_code == 200
    assert response.data[0]["id"] == str(question.pk)
    assert response.data[0]["source_reference"] == "منبع آزمون معتبر"


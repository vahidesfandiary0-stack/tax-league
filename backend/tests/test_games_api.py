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
    QuestionOption.objects.create(
        question=question, position=1, text="گزینه صحیح", is_correct=True
    )
    QuestionOption.objects.create(
        question=question, position=2, text="گزینه نادرست", is_correct=False
    )
    Question.objects.filter(pk=question.pk).update(status=Question.Status.PUBLISHED)
    return question


@pytest.mark.django_db
def test_game_question_endpoint_requires_authentication():
    response = APIClient().get("/api/v1/questions/games/quiz/")
    assert response.status_code == 401


@pytest.mark.django_db
def test_game_question_endpoint_returns_answer_key_only_for_valid_published_questions():
    user = get_user_model().objects.create_user(
        phone_number="09120000081", display_name="کاربر بازی"
    )
    today = timezone.localdate()
    valid = make_published_question(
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
    assert item["source_reference"] == "منبع آزمون معتبر"
    assert item["explanation"] == "توضیح پاسخ"
    assert len(item["options"]) == 2
    assert any(option["is_correct"] for option in item["options"])


@pytest.mark.django_db
def test_public_question_endpoint_still_hides_answer_key():
    user = get_user_model().objects.create_user(
        phone_number="09120000082", display_name="کاربر بازی"
    )
    question = make_published_question(user, "سؤال عمومی بدون پاسخ‌نامه")

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get(f"/api/v1/questions/{question.pk}/")

    assert response.status_code == 200
    assert all("is_correct" not in option for option in response.data["options"])

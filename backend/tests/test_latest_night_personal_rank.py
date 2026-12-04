from datetime import timedelta

import pytest
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APIClient

from apps.exams.models import Exam, ExamAttempt


@pytest.mark.django_db
def test_latest_night_board_keeps_top_ten_and_returns_personal_rank_outside_it():
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون شبانه رتبه شخصی",
        kind=Exam.Kind.NIGHT,
        duration_minutes=30,
        max_attempts=1,
        starts_at=now - timedelta(hours=2),
        ends_at=now - timedelta(minutes=30),
        status=Exam.Status.PUBLISHED,
        counts_for_league=True,
        requires_purchase=False,
        price_irr=0,
    )
    users = []
    for position in range(1, 12):
        user = get_user_model().objects.create_user(
            phone_number=f"0912888{position:04d}",
            display_name=f"شرکت‌کننده {position}",
        )
        users.append(user)
        score = 120 - position
        ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=now - timedelta(minutes=90),
            deadline_at=exam.ends_at,
            submitted_at=exam.ends_at - timedelta(seconds=10),
            score=score,
            correct_count=12 - position,
            wrong_count=position - 1,
            blank_count=0,
        )

    client = APIClient()
    client.force_authenticate(user=users[-1])
    response = client.get("/api/v1/league/night/latest-leaderboard/?limit=10")

    assert response.status_code == 200
    assert len(response.data["results"]) == 10
    assert [row["rank"] for row in response.data["results"]] == list(range(1, 11))
    assert response.data["results"][-1]["display_name"] == "شرکت‌کننده 10"
    assert response.data["personal_result"]["rank"] == 11
    assert response.data["personal_result"]["display_name"] == "شرکت‌کننده 11"
    assert response.data["personal_result"]["score"] == 109

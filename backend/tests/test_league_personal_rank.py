from datetime import timedelta

import pytest
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APIClient

from apps.exams.models import Exam, ExamAttempt
from apps.league.models import LeagueScoreEntry, LeagueSeason


@pytest.mark.django_db
def test_unsubscribed_user_gets_true_national_provincial_and_city_rank_outside_top_ten():
    now = timezone.now()
    season = LeagueSeason.objects.create(
        title="فصل رتبه شخصی",
        starts_at=now - timedelta(days=1),
        ends_at=now + timedelta(days=1),
        status=LeagueSeason.Status.ACTIVE,
    )

    users = []
    for position in range(1, 12):
        user = get_user_model().objects.create_user(
            phone_number=f"0912111{position:04d}",
            display_name=f"شرکت‌کننده {position}",
            province="خوزستان",
            province_verified=True,
            city="اهواز",
            city_verified=True,
        )
        users.append(user)

        score = 120 - position
        exam = Exam.objects.create(
            title=f"آزمون شبانه رتبه شخصی {position}",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            max_attempts=1,
            starts_at=now - timedelta(minutes=20),
            ends_at=now + timedelta(minutes=20),
            counts_for_league=True,
            requires_purchase=False,
            price_irr=0,
        )
        attempt = ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=now - timedelta(minutes=10),
            deadline_at=exam.ends_at,
            submitted_at=now,
            score=score,
            correct_count=score,
            wrong_count=0,
            blank_count=0,
        )
        LeagueScoreEntry.objects.create(
            season=season,
            attempt=attempt,
            user=user,
            score=score,
            correct_count=score,
            wrong_count=0,
            elapsed_seconds=300,
        )

    client = APIClient()
    client.force_authenticate(user=users[-1])

    national = client.get("/api/v1/league/leaderboard/?limit=10")
    provincial = client.get("/api/v1/league/provincial-leaderboard/?limit=10")
    city = client.get("/api/v1/league/city-leaderboard/?limit=10")
    personal = client.get("/api/v1/league/me/")

    for response in (national, provincial, city, personal):
        assert response.status_code == 200

    for response in (national, provincial, city):
        assert len(response.data["results"]) == 10
        assert [row["rank"] for row in response.data["results"]] == list(range(1, 11))
        assert all(row["display_name"] != "شرکت‌کننده 11" for row in response.data["results"])

    assert personal.data["rank"] == 11
    assert personal.data["provincial_rank"] == 11
    assert personal.data["city_rank"] == 11
    assert personal.data["total_score"] == 109
    assert personal.data["display_name"] == "شرکت‌کننده 11"

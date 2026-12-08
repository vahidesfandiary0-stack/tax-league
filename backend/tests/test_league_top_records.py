from datetime import timedelta

import pytest
from django.contrib.auth import get_user_model
from django.utils import timezone
from rest_framework.test import APIClient

from apps.exams.models import Exam, ExamAttempt


@pytest.mark.django_db
def test_top_five_contains_only_free_ended_official_night_exam_results():
    user = get_user_model().objects.create_user(phone_number="09123330001")
    now = timezone.now()

    def add_attempt(title, *, kind=Exam.Kind.NIGHT, price=0, counts=True, ends_delta=-1):
        exam = Exam.objects.create(
            title=title,
            kind=kind,
            duration_minutes=30,
            max_attempts=1,
            counts_for_league=counts,
            requires_purchase=False,
            price_irr=price,
            starts_at=now - timedelta(hours=2),
            ends_at=now + timedelta(hours=ends_delta),
            status=Exam.Status.PUBLISHED,
        )
        return ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=now - timedelta(hours=2),
            deadline_at=exam.ends_at,
            submitted_at=exam.ends_at - timedelta(minutes=5),
            score=20,
            correct_count=2,
            wrong_count=0,
            blank_count=0,
        )

    valid = add_attempt("آزمون شبانه پایان‌یافته")
    add_attempt("آزمون پولی", price=500000)
    add_attempt("آزمون هنوز تمام‌نشده", ends_delta=1)
    add_attempt("آزمون روزانه", kind=Exam.Kind.DAILY, counts=False)

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/league/me/top-records/")

    assert response.status_code == 200
    assert len(response.data["results"]) == 1
    assert response.data["results"][0]["attempt_id"] == str(valid.pk)


@pytest.mark.django_db
def test_top_records_include_early_submissions_before_legacy_exam_end():
    user = get_user_model().objects.create_user(phone_number="09123330009")
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون شبانه با تحویل زودهنگام",
        kind=Exam.Kind.NIGHT,
        duration_minutes=30,
        counts_for_league=True,
        requires_purchase=False,
        price_irr=0,
        starts_at=now - timedelta(minutes=5),
        ends_at=now + timedelta(hours=2),
        status=Exam.Status.PUBLISHED,
    )
    attempt = ExamAttempt.objects.create(
        exam=exam,
        user=user,
        status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=2),
        deadline_at=now + timedelta(minutes=28),
        submitted_at=now - timedelta(minutes=1),
        score=10,
        correct_count=1,
        wrong_count=0,
        blank_count=2,
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/league/me/top-records/")

    assert response.status_code == 200
    assert [row["attempt_id"] for row in response.data["results"]] == [str(attempt.pk)]


@pytest.mark.django_db
def test_top_five_is_free_and_keeps_best_result_once_per_exam():
    user = get_user_model().objects.create_user(phone_number="09123330002")
    now = timezone.now()

    expected_scores = [95, 88, 81, 74, 67, 60]
    for index, best_score in enumerate(expected_scores, start=1):
        exam = Exam.objects.create(
            title=f"آزمون شبانه شماره {index}",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            max_attempts=3,
            counts_for_league=True,
            requires_purchase=False,
            price_irr=0,
            starts_at=now - timedelta(days=index, hours=2),
            ends_at=now - timedelta(days=index),
            status=Exam.Status.ARCHIVED,
        )
        started_at = exam.starts_at + timedelta(minutes=5)
        # A weaker repeat must not displace the best result for this exam.
        ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=started_at,
            deadline_at=exam.ends_at,
            submitted_at=exam.ends_at - timedelta(minutes=10),
            score=best_score - 10,
            correct_count=5,
            wrong_count=2,
            blank_count=0,
        )
        ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=started_at,
            deadline_at=exam.ends_at,
            submitted_at=exam.ends_at - timedelta(minutes=5),
            score=best_score,
            correct_count=6,
            wrong_count=1,
            blank_count=0,
        )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/league/me/top-records/")

    assert response.status_code == 200
    assert len(response.data["results"]) == 5
    assert [row["score"] for row in response.data["results"]] == expected_scores[:5]
    assert len({row["exam_id"] for row in response.data["results"]}) == 5

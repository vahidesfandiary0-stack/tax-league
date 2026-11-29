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
            started_at=now - timedelta(hours=1),
            deadline_at=now - timedelta(minutes=30),
            submitted_at=now - timedelta(minutes=30),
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

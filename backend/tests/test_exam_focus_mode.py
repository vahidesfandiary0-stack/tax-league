import pytest
from datetime import timedelta
from types import SimpleNamespace

from django.test import RequestFactory
from django.utils import timezone

from apps.exams.focus import get_exam_focus_state
from apps.exams.models import Exam
from config.exam_focus_middleware import ExamFocusModeMiddleware


@pytest.mark.django_db
def test_exam_focus_mode_remains_disabled_during_a_published_exam():
    now = timezone.now()
    Exam.objects.create(
        title="آزمون سراسری",
        kind=Exam.Kind.WEEKLY,
        duration_minutes=30,
        starts_at=now - timedelta(minutes=2),
        ends_at=now + timedelta(minutes=28),
        status=Exam.Status.PUBLISHED,
    )

    assert get_exam_focus_state(now=now) == {
        "active": False,
        "ends_at": None,
        "exam_title": None,
        "exam_id": None,
    }


@pytest.mark.django_db
def test_focus_middleware_never_restricts_user_access_during_exam():
    now = timezone.now()
    Exam.objects.create(
        title="آزمون زمان‌بندی‌شده",
        kind=Exam.Kind.WEEKLY,
        duration_minutes=30,
        starts_at=now - timedelta(minutes=2),
        ends_at=now + timedelta(minutes=28),
        status=Exam.Status.PUBLISHED,
    )

    factory = RequestFactory()
    middleware = ExamFocusModeMiddleware(lambda request: SimpleNamespace(status_code=200))
    regular_user = SimpleNamespace(is_authenticated=True, is_staff=False)

    paths = (
        "/api/v1/questions/",
        "/api/v1/payments/plans/",
        "/api/v1/notifications/",
        "/api/v1/support/",
        "/api/v1/league/",
        "/api/v1/exams/123/start/",
    )
    for path in paths:
        request = factory.get(path)
        request.user = regular_user
        assert middleware(request).status_code == 200, path

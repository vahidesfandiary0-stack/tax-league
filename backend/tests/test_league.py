from datetime import timedelta
from unittest.mock import patch

import pytest
from django.contrib.auth import get_user_model
from django.core.exceptions import ValidationError
from django.db import IntegrityError, transaction
from django.utils import timezone
from rest_framework.test import APIClient

from apps.exams.models import Exam, ExamAttempt
from apps.exams.services import publish_exam
from apps.league.models import LeagueScoreAdjustment, LeagueScoreEntry, LeagueSeason, LeagueSeasonEvent
from apps.league.services import activate_season, adjust_score, close_season, record_attempt_score


def make_season(title="فصل آزمایشی", *, starts_at=None, ends_at=None):
    now = timezone.now()
    return LeagueSeason.objects.create(
        title=title,
        starts_at=starts_at or now - timedelta(days=1),
        ends_at=ends_at or now + timedelta(days=1),
    )


def make_official_attempt(user, *, submitted_at=None, score=17):
    now = submitted_at or timezone.now()
    exam = Exam.objects.create(
        title="آزمون رسمی", kind=Exam.Kind.NIGHT,
        duration_minutes=30, max_attempts=1, counts_for_league=True,
        starts_at=now - timedelta(minutes=30),
        ends_at=now + timedelta(minutes=30),
    )
    return ExamAttempt.objects.create(
        exam=exam, user=user, status=ExamAttempt.Status.SUBMITTED,
        started_at=now - timedelta(minutes=10),
        deadline_at=now + timedelta(minutes=20),
        submitted_at=now, score=score, correct_count=2,
        wrong_count=1, blank_count=0,
    )


@pytest.mark.django_db
def test_season_activation_and_closure_create_immutable_audit_events():
    user = get_user_model().objects.create_user(phone_number="09124440001")
    season = make_season()

    active = activate_season(season.pk, user, note="شروع رسمی")
    assert active.status == LeagueSeason.Status.ACTIVE
    assert active.events.count() == 1
    assert active.events.first().kind == LeagueSeasonEvent.Kind.ACTIVATED

    with patch("apps.league.services.timezone.now", return_value=season.ends_at + timedelta(seconds=1)):
        closed = close_season(season.pk, user, note="پایان فصل")
    assert closed.status == LeagueSeason.Status.CLOSED
    assert closed.events.count() == 2
    assert list(closed.events.values_list("kind", flat=True)) == [
        LeagueSeasonEvent.Kind.ACTIVATED, LeagueSeasonEvent.Kind.CLOSED
    ]


@pytest.mark.django_db
def test_season_cannot_activate_before_start_or_close_early():
    user = get_user_model().objects.create_user(phone_number="09124440002")
    future = make_season(
        "فصل آینده",
        starts_at=timezone.now() + timedelta(days=1),
        ends_at=timezone.now() + timedelta(days=2),
    )
    with pytest.raises(ValidationError):
        activate_season(future.pk, user)

    active = make_season("فصل جاری")
    activate_season(active.pk, user)
    with pytest.raises(ValidationError):
        close_season(active.pk, user)


@pytest.mark.django_db
def test_database_allows_only_one_active_season():
    first = make_season("اول")
    second = make_season("دوم")
    LeagueSeason.objects.filter(pk=first.pk).update(status=LeagueSeason.Status.ACTIVE)

    with pytest.raises(IntegrityError):
        with transaction.atomic():
            LeagueSeason.objects.filter(pk=second.pk).update(
                status=LeagueSeason.Status.ACTIVE
            )


@pytest.mark.django_db
def test_record_attempt_score_is_idempotent_and_uses_active_season():
    user = get_user_model().objects.create_user(phone_number="09124440003")
    season = make_season()
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.ACTIVE)
    attempt = make_official_attempt(user)

    first = record_attempt_score(attempt.pk)
    second = record_attempt_score(attempt.pk)

    assert first.pk == second.pk
    assert LeagueScoreEntry.objects.filter(attempt=attempt).count() == 1
    assert first.season_id == season.pk
    assert first.score == 17


@pytest.mark.django_db
def test_score_from_outside_active_season_is_not_added_to_any_season():
    user = get_user_model().objects.create_user(phone_number="09124440004")
    attempt = make_official_attempt(user)

    assert record_attempt_score(attempt.pk) is None
    assert not LeagueScoreEntry.objects.filter(attempt=attempt).exists()


@pytest.mark.django_db
def test_paid_night_exam_never_creates_an_official_league_score_entry():
    user = get_user_model().objects.create_user(phone_number="09124440018")
    attempt = make_official_attempt(user)
    Exam.objects.filter(pk=attempt.exam_id).update(price_irr=500000)

    assert record_attempt_score(attempt.pk) is None
    assert not LeagueScoreEntry.objects.filter(attempt=attempt).exists()


@pytest.mark.django_db
def test_night_exam_with_nonzero_price_cannot_be_published():
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون شبانه غیررایگان",
        kind=Exam.Kind.NIGHT,
        duration_minutes=30,
        max_attempts=1,
        starts_at=now - timedelta(minutes=1),
        ends_at=now + timedelta(minutes=30),
        counts_for_league=True,
        requires_purchase=False,
        price_irr=500000,
    )

    with pytest.raises(ValidationError):
        publish_exam(exam.pk)
    with pytest.raises(ValidationError):
        exam.full_clean()


@pytest.mark.django_db
def test_attempt_outside_shared_night_exam_window_never_enters_score_ledger():
    user = get_user_model().objects.create_user(phone_number="09124440019")
    attempt = make_official_attempt(user)
    ExamAttempt.objects.filter(pk=attempt.pk).update(
        started_at=attempt.exam.starts_at - timedelta(seconds=1)
    )

    assert record_attempt_score(attempt.pk) is None
    assert not LeagueScoreEntry.objects.filter(attempt=attempt).exists()


@pytest.mark.django_db
def test_my_stats_can_read_closed_season_history():
    user_model = get_user_model()
    user = user_model.objects.create_user(
        phone_number="09124440005", display_name="شرکت‌کننده"
    )
    season = make_season("فصل بایگانی")
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.CLOSED)
    attempt = make_official_attempt(user)
    LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get(f"/api/v1/league/me/?season={season.pk}")

    assert response.status_code == 200
    assert response.data["season"]["status"] == LeagueSeason.Status.CLOSED
    assert response.data["rank"] == 1
    assert response.data["total_score"] == 17
    assert response.data["exams_count"] == 1


@pytest.mark.django_db
def test_leaderboard_limit_is_validated():
    user = get_user_model().objects.create_user(phone_number="09124440006")
    season = make_season()
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.ACTIVE)
    client = APIClient()
    client.force_authenticate(user=user)

    invalid = client.get("/api/v1/league/leaderboard/?limit=10000")
    malformed = client.get("/api/v1/league/leaderboard/?limit=abc")

    assert invalid.status_code == 400
    assert malformed.status_code == 400



@pytest.mark.django_db
def test_score_ledger_and_season_events_are_immutable():
    user = get_user_model().objects.create_user(phone_number="09124440007")
    season = make_season()
    activate_season(season.pk, user)
    event = season.events.first()

    event.note = "دستکاری سابقه"
    with pytest.raises(ValidationError):
        event.save()
    with pytest.raises(ValidationError):
        LeagueSeasonEvent.objects.filter(pk=event.pk).update(note="تغییر گروهی")
    with pytest.raises(ValidationError):
        LeagueSeasonEvent.objects.filter(pk=event.pk).delete()

    attempt = make_official_attempt(user)
    entry = LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )
    entry.score = 999
    with pytest.raises(ValidationError):
        entry.save()
    with pytest.raises(ValidationError):
        entry.delete()
    with pytest.raises(ValidationError):
        LeagueScoreEntry.objects.filter(pk=entry.pk).update(score=1000)
    with pytest.raises(ValidationError):
        LeagueScoreEntry.objects.filter(pk=entry.pk).delete()



@pytest.mark.django_db
def test_season_status_cannot_be_changed_through_regular_model_save():
    season = make_season("فصل فقط پیش‌نویس")
    season.status = LeagueSeason.Status.ACTIVE

    with pytest.raises(ValidationError):
        season.save()


@pytest.mark.django_db
def test_closed_season_score_correction_is_append_only_and_idempotent():
    from uuid import uuid4

    user = get_user_model().objects.create_user(phone_number="09124440008")
    manager = get_user_model().objects.create_superuser(
        phone_number="09124440009", password="not-used"
    )
    season = make_season("فصل اصلاح امتیاز")
    activate_season(season.pk, manager)
    attempt = make_official_attempt(user)
    entry = LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )
    with patch("apps.league.services.timezone.now", return_value=season.ends_at + timedelta(seconds=1)):
        close_season(season.pk, manager)
    key = uuid4()
    first = adjust_score(entry.pk, manager, 3, "اصلاح نتیجه بررسی‌شده", key)
    second = adjust_score(entry.pk, manager, 3, "اصلاح نتیجه بررسی‌شده", key)
    assert first.pk == second.pk
    assert LeagueScoreAdjustment.objects.filter(entry=entry).count() == 1
    client = APIClient()
    client.force_authenticate(user=user)
    stats = client.get(f"/api/v1/league/me/?season={season.pk}")
    assert stats.data["total_score"] == 20
    assert stats.data["rank"] == 1
    board = client.get(f"/api/v1/league/leaderboard/?season={season.pk}")
    assert board.status_code == 200
    assert board.data["results"][0]["total_score"] == 20
    assert entry.score == 17
    with pytest.raises(ValidationError):
        first.delete()


@pytest.mark.django_db
def test_score_correction_requires_closed_season_and_reason():
    from uuid import uuid4

    user = get_user_model().objects.create_user(phone_number="09124440010")
    manager = get_user_model().objects.create_superuser(
        phone_number="09124440011", password="not-used"
    )
    season = make_season("فصل هنوز فعال")
    activate_season(season.pk, manager)
    attempt = make_official_attempt(user)
    entry = LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )
    with pytest.raises(ValidationError):
        adjust_score(entry.pk, manager, 2, "اصلاح", uuid4())


@pytest.mark.django_db
def test_score_correction_rejects_non_manager_and_reused_key_with_different_payload():
    from uuid import uuid4

    user = get_user_model().objects.create_user(phone_number="09124440012")
    manager = get_user_model().objects.create_superuser(
        phone_number="09124440013", password="not-used"
    )
    season = make_season("فصل کنترل اصلاح")
    activate_season(season.pk, manager)
    attempt = make_official_attempt(user)
    entry = LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )
    with patch("apps.league.services.timezone.now", return_value=season.ends_at + timedelta(seconds=1)):
        close_season(season.pk, manager)
    with pytest.raises(ValidationError):
        adjust_score(entry.pk, user, 1, "بدون مجوز", uuid4())

    key = uuid4()
    adjust_score(entry.pk, manager, 1, "اصلاح معتبر", key)
    with pytest.raises(ValidationError):
        adjust_score(entry.pk, manager, 2, "اصلاح متفاوت", key)


@pytest.mark.django_db
def test_user_can_file_one_appeal_and_manager_approval_adjusts_official_score():
    from apps.league.models import LeagueAppeal

    user = get_user_model().objects.create_user(phone_number="09124440014", display_name="معترض")
    manager = get_user_model().objects.create_superuser(phone_number="09124440015", password="unused")
    season = make_season("فصل اعتراض", ends_at=timezone.now() + timedelta(hours=1))
    activate_season(season.pk, manager)
    attempt = make_official_attempt(user)
    entry = LeagueScoreEntry.objects.create(
        season=season, attempt=attempt, user=user, score=17,
        correct_count=2, wrong_count=1, elapsed_seconds=600,
    )
    client = APIClient()
    client.force_authenticate(user=user)
    filed = client.post("/api/v1/league/appeals/", {
        "attempt_id": str(attempt.pk), "reason": "اشکال در تصحیح",
        "details": "لطفاً پاسخ سؤال دوم دوباره بررسی شود.",
    }, format="json")
    assert filed.status_code == 201
    appeal_id = filed.data["id"]
    duplicate = client.post("/api/v1/league/appeals/", {
        "attempt_id": str(attempt.pk), "reason": "اعتراض مجدد",
        "details": "ثبت تکراری",
    }, format="json")
    assert duplicate.status_code == 400

    with patch("apps.league.services.timezone.now", return_value=season.ends_at + timedelta(seconds=1)):
        close_season(season.pk, manager)
    client.force_authenticate(user=manager)
    reviewed = client.post(f"/api/v1/league/appeals/{appeal_id}/review/", {
        "decision": "approved", "decision_note": "بررسی مجدد انجام شد.",
        "score_delta": 2,
    }, format="json")
    assert reviewed.status_code == 200
    assert reviewed.data["status"] == LeagueAppeal.Status.APPROVED
    assert reviewed.data["score_delta"] == 2
    entry.refresh_from_db()
    assert entry.score == 17
    assert entry.adjustments.get().score_delta == 2


@pytest.mark.django_db
def test_user_cannot_read_or_appeal_another_users_attempt():
    owner = get_user_model().objects.create_user(phone_number="09124440016")
    other = get_user_model().objects.create_user(phone_number="09124440017")
    attempt = make_official_attempt(owner)
    client = APIClient()
    client.force_authenticate(user=other)
    response = client.post("/api/v1/league/appeals/", {
        "attempt_id": str(attempt.pk), "reason": "اعتراض",
        "details": "این تلاش متعلق به من نیست.",
    }, format="json")
    assert response.status_code == 400
    assert not hasattr(attempt, "league_appeal")


@pytest.mark.django_db
def test_appeal_review_requires_league_permission():
    user = get_user_model().objects.create_user(phone_number="09124440018")
    staff = get_user_model().objects.create_user(phone_number="09124440019", is_staff=True)
    season = make_season("فصل اعتراض بدون مجوز")
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.ACTIVE)
    attempt = make_official_attempt(user)
    from apps.league.models import LeagueAppeal
    appeal = LeagueAppeal.objects.create(
        attempt=attempt, user=user, reason="بررسی", details="شرح"
    )
    client = APIClient()
    client.force_authenticate(user=staff)
    response = client.post(f"/api/v1/league/appeals/{appeal.pk}/review/", {
        "decision": "rejected", "decision_note": "بررسی شد.",
    }, format="json")
    assert response.status_code == 400
    appeal.refresh_from_db()
    assert appeal.status == LeagueAppeal.Status.PENDING

@pytest.mark.django_db
def test_only_best_attempt_per_user_and_night_exam_contributes_to_league():
    user = get_user_model().objects.create_user(phone_number="09124440020")
    season = make_season("فصل بهترین تلاش")
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.ACTIVE)
    now = timezone.now()
    exam = Exam.objects.create(
        title="آزمون شبانه تکرارشونده", kind=Exam.Kind.NIGHT,
        starts_at=now - timedelta(hours=1), ends_at=now + timedelta(hours=1),
        counts_for_league=True,
    )
    attempts = []
    for index, score in enumerate((40, 70)):
        submitted = now - timedelta(minutes=10 - index * 5)
        attempts.append(ExamAttempt.objects.create(
            exam=exam, user=user, status=ExamAttempt.Status.SUBMITTED,
            started_at=submitted - timedelta(minutes=5),
            deadline_at=submitted + timedelta(minutes=20),
            submitted_at=submitted, score=score,
            correct_count=score // 10, wrong_count=0, blank_count=0,
        ))
    for attempt in attempts:
        record_attempt_score(attempt.pk)

    client = APIClient()
    client.force_authenticate(user=user)
    board = client.get("/api/v1/league/leaderboard/")
    stats = client.get("/api/v1/league/me/")
    assert board.status_code == 200
    assert board.data["results"][0]["total_score"] == 70
    assert stats.data["total_score"] == 70
    assert stats.data["exams_count"] == 1

@pytest.mark.django_db
def test_provincial_leaderboard_includes_only_verified_users_in_own_province():
    user_model = get_user_model()
    owner = user_model.objects.create_user(
        phone_number="09124440101", province="تهران", province_verified=True
    )
    same_province = user_model.objects.create_user(
        phone_number="09124440102", province="تهران", province_verified=True
    )
    unverified = user_model.objects.create_user(
        phone_number="09124440103", province="تهران", province_verified=False
    )
    other_province = user_model.objects.create_user(
        phone_number="09124440104", province="اصفهان", province_verified=True
    )
    season = make_season("فصل رتبه استانی")
    LeagueSeason.objects.filter(pk=season.pk).update(status=LeagueSeason.Status.ACTIVE)

    for participant, score in (
        (owner, 80), (same_province, 90), (unverified, 100), (other_province, 110)
    ):
        attempt = make_official_attempt(participant, score=score)
        record_attempt_score(attempt.pk)

    client = APIClient()
    client.force_authenticate(user=owner)
    response = client.get("/api/v1/league/provincial-leaderboard/?limit=20")
    assert response.status_code == 200
    assert response.data["verified"] is True
    assert response.data["province"] == "تهران"
    assert [row["total_score"] for row in response.data["results"]] == [90, 80]

    owner.province_verified = False
    owner.save(update_fields=["province_verified"])
    hidden = client.get("/api/v1/league/provincial-leaderboard/?limit=20")
    assert hidden.status_code == 200
    assert hidden.data["results"] == []
    assert hidden.data["verified"] is False



@pytest.mark.django_db
def test_top_five_records_are_free_and_one_per_official_night_exam():
    user = get_user_model().objects.create_user(phone_number="09124440101")
    for score in range(10, 70, 10):
        attempt = make_official_attempt(user, score=score)
        Exam.objects.filter(pk=attempt.exam_id).update(
            status=Exam.Status.PUBLISHED,
            ends_at=attempt.submitted_at,
        )

    client = APIClient()
    client.force_authenticate(user=user)
    response = client.get("/api/v1/league/me/top-records/")

    assert response.status_code == 200
    assert len(response.data["results"]) == 5
    assert [row["score"] for row in response.data["results"]] == [60, 50, 40, 30, 20]
    assert len({row["exam_id"] for row in response.data["results"]}) == 5

from datetime import timedelta

from django.test import TestCase
from django.utils import timezone
from rest_framework.test import APIRequestFactory, force_authenticate

from apps.accounts.models import User
from apps.exams.models import Exam, ExamAttempt
from .models import LeagueScoreEntry, LeagueSeason
from .services import record_attempt_score, top_records_for_user
from .views import LatestNightExamLeaderboardView


class LatestNightExamLeaderboardTests(TestCase):
    def setUp(self):
        self.factory = APIRequestFactory()
        self.viewer = User.objects.create_user("+989120000010")
        self.view = LatestNightExamLeaderboardView.as_view()

    def make_exam(self, *, title, ends_at, kind=Exam.Kind.NIGHT, paid=False):
        starts_at = ends_at - timedelta(hours=2)
        return Exam.objects.create(
            title=title,
            kind=kind,
            status=Exam.Status.PUBLISHED,
            starts_at=starts_at,
            ends_at=ends_at,
            counts_for_league=(kind == Exam.Kind.NIGHT),
            requires_purchase=paid,
            price_irr=(100000 if paid else 0),
        )

    def add_attempt(self, exam, user, *, score, correct, wrong, elapsed, status=None):
        status = status or ExamAttempt.Status.SUBMITTED
        started_at = exam.starts_at + timedelta(minutes=10)
        submitted_at = started_at + timedelta(seconds=elapsed)
        return ExamAttempt.objects.create(
            exam=exam,
            user=user,
            status=status,
            started_at=started_at,
            deadline_at=exam.ends_at,
            submitted_at=submitted_at if status != ExamAttempt.Status.IN_PROGRESS else None,
            score=score if status != ExamAttempt.Status.IN_PROGRESS else None,
            correct_count=correct,
            wrong_count=wrong,
        )

    def get_response(self, limit=100):
        request = self.factory.get(
            "/api/league/night/latest-leaderboard/",
            {"limit": limit},
        )
        force_authenticate(request, user=self.viewer)
        return self.view(request)

    def test_returns_latest_completed_free_night_exam_and_uses_fair_tiebreaks(self):
        now = timezone.now()
        older = self.make_exam(
            title="آزمون شبانه قدیمی",
            ends_at=now - timedelta(days=2),
        )
        self.add_attempt(
            older,
            User.objects.create_user("+989120000011", display_name="قدیمی"),
            score=100, correct=10, wrong=0, elapsed=20,
        )

        latest = self.make_exam(
            title="آزمون شبانه جدید",
            ends_at=now - timedelta(minutes=5),
        )
        more_correct = User.objects.create_user("+989120000012", display_name="پاسخ صحیح بیشتر")
        fewer_wrong = User.objects.create_user("+989120000013", display_name="غلط کمتر")
        faster = User.objects.create_user("+989120000014", display_name="سریع‌تر")
        same_metrics_later_id = User.objects.create_user("+989120000015", display_name="شناسه بزرگ‌تر")
        slower_more_wrong = User.objects.create_user("+989120000016", display_name="غلط بیشتر")

        self.add_attempt(latest, more_correct, score=20, correct=4, wrong=0, elapsed=200)
        self.add_attempt(latest, fewer_wrong, score=20, correct=3, wrong=0, elapsed=120)
        self.add_attempt(latest, faster, score=20, correct=3, wrong=0, elapsed=60)
        self.add_attempt(latest, same_metrics_later_id, score=20, correct=3, wrong=0, elapsed=60)
        self.add_attempt(latest, slower_more_wrong, score=20, correct=3, wrong=1, elapsed=10)

        response = self.get_response()

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.data["exam"]["title"], "آزمون شبانه جدید")
        self.assertEqual(
            [row["display_name"] for row in response.data["results"]],
            ["پاسخ صحیح بیشتر", "سریع‌تر", "شناسه بزرگ‌تر", "غلط کمتر", "غلط بیشتر"],
        )
        self.assertEqual([row["rank"] for row in response.data["results"]], [1, 2, 3, 4, 5])
        self.assertNotIn("phone_number", response.data["results"][0])

    def test_published_night_exam_without_shared_dates_appears_in_board_and_top_five(self):
        now = timezone.now()
        season = LeagueSeason.objects.create(
            title="فصل آزمون با زمان اختصاصی",
            starts_at=now - timedelta(hours=1),
            ends_at=now + timedelta(hours=2),
            status=LeagueSeason.Status.ACTIVE,
        )
        exam = Exam.objects.create(
            title="آزمون شبانه بدون زمان مشترک",
            kind=Exam.Kind.NIGHT,
            status=Exam.Status.PUBLISHED,
            counts_for_league=True,
            requires_purchase=False,
            price_irr=0,
        )
        started_at = now - timedelta(minutes=5)
        attempt = ExamAttempt.objects.create(
            exam=exam,
            user=self.viewer,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=started_at,
            deadline_at=started_at + timedelta(minutes=30),
            submitted_at=now,
            score=25,
            correct_count=3,
            wrong_count=1,
            blank_count=0,
        )

        entry = record_attempt_score(attempt.pk)
        self.assertIsNotNone(entry)
        self.assertEqual(entry.season_id, season.pk)

        response = self.get_response()
        self.assertEqual(response.data["exam"]["title"], exam.title)
        self.assertEqual(response.data["results"][0]["display_name"], self.viewer.display_name or "کاربر")

        records = top_records_for_user(self.viewer, limit=5)
        self.assertEqual(len(records), 1)
        self.assertEqual(records[0]["exam_id"], str(exam.pk))
        self.assertEqual(records[0]["score"], 25)

    def test_ignores_paid_exams_and_non_night_exams(self):
        now = timezone.now()
        self.make_exam(
            title="آزمون شبانه پولی",
            ends_at=now - timedelta(minutes=2),
            paid=True,
        )
        self.make_exam(
            title="آزمون روزانه",
            ends_at=now - timedelta(minutes=1),
            kind=Exam.Kind.DAILY,
        )

        response = self.get_response()

        self.assertEqual(response.status_code, 200)
        self.assertIsNone(response.data["exam"])
        self.assertEqual(response.data["results"], [])

    def test_ignores_in_progress_attempts_and_applies_limit(self):
        now = timezone.now()
        exam = self.make_exam(
            title="آزمون شبانه",
            ends_at=now - timedelta(minutes=5),
        )
        for index in range(3):
            user = User.objects.create_user(
                f"+98912000002{index}",
                display_name=f"کاربر {index}",
            )
            self.add_attempt(
                exam, user, score=30-index, correct=3, wrong=0, elapsed=60+index,
            )
        active_user = User.objects.create_user("+989120000029", display_name="در حال آزمون")
        self.add_attempt(
            exam, active_user, score=99, correct=9, wrong=0, elapsed=30,
            status=ExamAttempt.Status.IN_PROGRESS,
        )
        expired_user = User.objects.create_user("+989120000030", display_name="منقضی‌شده با ثبت دیرهنگام")
        ExamAttempt.objects.create(
            exam=exam,
            user=expired_user,
            status=ExamAttempt.Status.EXPIRED,
            started_at=exam.starts_at + timedelta(minutes=10),
            deadline_at=exam.ends_at,
            submitted_at=now,
            score=40,
            correct_count=4,
            wrong_count=0,
        )

        response = self.get_response(limit=2)

        self.assertEqual(len(response.data["results"]), 2)
        self.assertNotIn(
            "در حال آزمون",
            [row["display_name"] for row in response.data["results"]],
        )
        self.assertIn(
            "منقضی‌شده با ثبت دیرهنگام",
            [row["display_name"] for row in response.data["results"]],
        )

    def test_rejects_invalid_limit(self):
        response = self.get_response(limit=0)
        self.assertEqual(response.status_code, 400)

    def test_scheduler_finalized_expired_attempt_counts_for_night_exam(self):
        now = timezone.now()
        exam = self.make_exam(
            title="آزمون شبانه منقضی‌شده",
            ends_at=now - timedelta(minutes=5),
        )
        season = LeagueSeason.objects.create(
            title="فصل پوشش‌دهنده آزمون",
            starts_at=exam.starts_at - timedelta(days=1),
            ends_at=exam.ends_at,
            status=LeagueSeason.Status.CLOSED,
        )
        started_at = exam.starts_at + timedelta(minutes=10)
        attempt = ExamAttempt.objects.create(
            exam=exam,
            user=self.viewer,
            status=ExamAttempt.Status.EXPIRED,
            started_at=started_at,
            deadline_at=exam.ends_at,
            submitted_at=now,
            score=25,
            correct_count=3,
            wrong_count=1,
        )

        entry = record_attempt_score(attempt.pk)

        self.assertIsNotNone(entry)
        self.assertEqual(entry.season_id, season.pk)
        self.assertEqual(entry.score, 25)

    def test_free_top_five_includes_scheduler_finalized_expired_result(self):
        now = timezone.now()
        exam = self.make_exam(
            title="آزمون شبانه برای پنج رکورد",
            ends_at=now - timedelta(minutes=5),
        )
        started_at = exam.starts_at + timedelta(minutes=10)
        ExamAttempt.objects.create(
            exam=exam,
            user=self.viewer,
            status=ExamAttempt.Status.EXPIRED,
            started_at=started_at,
            deadline_at=exam.ends_at,
            submitted_at=now,
            score=35,
            correct_count=4,
            wrong_count=1,
        )

        records = top_records_for_user(self.viewer, limit=5)

        self.assertEqual(len(records), 1)
        self.assertEqual(records[0]["score"], 35)
        self.assertEqual(records[0]["exam_title"], "آزمون شبانه برای پنج رکورد")


    def test_personal_rank_is_returned_outside_top_ten_without_replacing_top_ten(self):
        now = timezone.now()
        exam = self.make_exam(
            title="آزمون شبانه رتبه شخصی خارج از ده نفر",
            ends_at=now - timedelta(minutes=5),
        )
        participants = []
        for index in range(12):
            user = self.viewer if index == 11 else User.objects.create_user(
                f"+989120001{index:03d}",
                display_name=f"رتبه‌آزمایی {index + 1}",
            )
            participants.append(user)
            self.add_attempt(
                exam,
                user,
                score=100 - index,
                correct=10 - (index // 2),
                wrong=index,
                elapsed=30 + index,
            )

        response = self.get_response(limit=10)

        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.data["results"]), 10)
        self.assertEqual(
            [row["rank"] for row in response.data["results"]],
            list(range(1, 11)),
        )
        self.assertNotIn(
            self.viewer.display_name,
            [row["display_name"] for row in response.data["results"]],
        )
        self.assertEqual(response.data["personal_result"]["rank"], 12)
        self.assertEqual(
            response.data["personal_result"]["display_name"],
            self.viewer.display_name or "کاربر",
        )

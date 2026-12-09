from datetime import timedelta

from django.core.exceptions import ValidationError
from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User
from apps.exams.models import Exam, ExamAttempt, ExamQuestion
from apps.league.models import LeagueScoreEntry, LeagueSeason
from apps.league.services import activate_season, record_attempt_score
from apps.questions.models import Question, QuestionOption
from apps.exams.services import finalize_attempt, publish_exam, save_answer, save_answers_batch, start_attempt


class NightExamRulesTests(TestCase):
    def setUp(self):
        self.user = User.objects.create_user("+989120000001", display_name="کاربر آزمایشی")

    def test_non_night_exam_cannot_count_for_league(self):
        exam = Exam(
            title="آزمون روزانه آزمایشی",
            kind=Exam.Kind.DAILY,
            counts_for_league=True,
        )
        with self.assertRaises(ValidationError):
            exam.clean()

    def test_night_exam_does_not_require_a_shared_admission_window(self):
        exam = Exam(
            title="آزمون شبانه بدون بازه مشترک",
            kind=Exam.Kind.NIGHT,
            counts_for_league=True,
            duration_minutes=30,
        )
        exam.clean()
        self.assertIsNone(exam.starts_at)
        self.assertIsNone(exam.ends_at)

    def test_night_exam_ignores_legacy_shared_window_dates(self):
        now = timezone.now()
        exam = Exam(
            title="آزمون شبانه مستقل از زمان مشترک",
            kind=Exam.Kind.NIGHT,
            counts_for_league=True,
            starts_at=now + timedelta(days=2),
            ends_at=now - timedelta(days=1),
            duration_minutes=30,
        )
        # Legacy dates do not control night-exam admission or validation.
        exam.clean()

    def test_night_exam_must_count_for_league(self):
        exam = Exam(
            title="آزمون شبانه غیررسمی",
            kind=Exam.Kind.NIGHT,
            starts_at=timezone.now(),
            ends_at=timezone.now() + timedelta(minutes=30),
        )
        with self.assertRaises(ValidationError):
            exam.clean()

    def test_night_exam_must_be_free(self):
        exam = Exam(
            title="آزمون شبانه آزمایشی",
            kind=Exam.Kind.NIGHT,
            counts_for_league=True,
            starts_at=timezone.now(),
            ends_at=timezone.now() + timedelta(minutes=30),
            requires_purchase=True,
            price_irr=1000,
        )
        with self.assertRaises(ValidationError):
            exam.clean()

    def test_only_night_exam_can_write_league_score(self):
        now = timezone.now()
        exam = Exam.objects.create(
            title="آزمون روزانه بدون اثر بر لیگ",
            kind=Exam.Kind.DAILY,
            counts_for_league=False,
        )
        attempt = ExamAttempt.objects.create(
            exam=exam,
            user=self.user,
            status=ExamAttempt.Status.SUBMITTED,
            started_at=now - timedelta(minutes=5),
            deadline_at=now + timedelta(minutes=25),
            submitted_at=now,
            score=10,
            correct_count=1,
        )
        self.assertIsNone(record_attempt_score(attempt.pk))

    def test_night_exam_can_publish_and_score_a_pending_review_question(self):
        now = timezone.now()
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال در انتظار بررسی",
            explanation="توضیح پاسخ",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 2),
            )

        season = LeagueSeason.objects.create(
            title="فصل آزمایشی آزمون بررسی‌نشده",
            starts_at=now - timedelta(minutes=10),
            ends_at=now + timedelta(hours=1),
        )
        activate_season(season.pk, self.user)

        exam = Exam.objects.create(
            title="آزمون شبانه با سؤال بررسی‌نشده",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        published = publish_exam(exam.pk)
        self.assertEqual(published.status, Exam.Status.PUBLISHED)
        self.assertEqual(published.duration_minutes, 30)
        self.assertIsNone(published.starts_at)
        self.assertIsNone(published.ends_at)

        attempt = start_attempt(exam.pk, self.user)
        attempt_question = attempt.questions.first()
        correct_option = attempt_question.options.get(is_correct=True)
        save_answer(attempt.pk, attempt_question.pk, correct_option.pk, self.user)
        from unittest.mock import patch
        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=61),
        ):
            result = finalize_attempt(attempt.pk, self.user)
        self.assertEqual(result.status, ExamAttempt.Status.EXPIRED)
        self.assertEqual(result.correct_count, 1)
        self.assertEqual(result.score, 10)
        self.assertTrue(LeagueScoreEntry.objects.filter(attempt=result, season=season).exists())

    def test_user_cannot_start_same_night_exam_twice_after_finalization(self):
        now = timezone.now()
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال آزمون شبانه",
            explanation="توضیح پاسخ",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )

        exam = Exam.objects.create(
            title="آزمون شبانه با یک نوبت شرکت",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            starts_at=now - timedelta(minutes=1),
            ends_at=now + timedelta(minutes=30),
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)

        first_attempt = start_attempt(exam.pk, self.user)
        submitted = finalize_attempt(first_attempt.pk, self.user)
        self.assertEqual(submitted.status, ExamAttempt.Status.SUBMITTED)

        # A voluntary early submission also permanently consumes the only try.
        with self.assertRaises(ValidationError):
            start_attempt(exam.pk, self.user)

    def test_saved_partial_answers_are_restored_and_scored_on_exit(self):
        questions = []
        for index in range(2):
            question = Question.objects.create(
                subject=Question.Subject.DIRECT_TAX,
                prompt=f"سؤال جزئی {index + 1}",
                status=Question.Status.PENDING,
                author=self.user,
            )
            for position in range(1, 5):
                QuestionOption.objects.create(
                    question=question,
                    position=position,
                    text=f"گزینه {position}",
                    is_correct=(position == 2),
                )
            questions.append(question)

        exam = Exam.objects.create(
            title="آزمون شبانه ثبت پاسخ جزئی",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            counts_for_league=True,
            requires_purchase=False,
        )
        for position, question in enumerate(questions, start=1):
            ExamQuestion.objects.create(exam=exam, question=question, position=position)
        publish_exam(exam.pk)

        attempt = start_attempt(exam.pk, self.user)
        first = attempt.questions.get(position=1)
        correct_option = first.options.get(is_correct=True)
        save_answer(attempt.pk, first.pk, correct_option.pk, self.user)

        # Re-entering the exam restores the same in-progress attempt and its
        # server-persisted answer; it must never create a second attempt.
        resumed = start_attempt(exam.pk, self.user)
        self.assertEqual(resumed.pk, attempt.pk)
        restored_first = resumed.questions.get(position=1)
        self.assertEqual(
            restored_first.answer.selected_option_id,
            correct_option.pk,
        )

        result = finalize_attempt(resumed.pk, self.user)
        self.assertEqual(result.status, ExamAttempt.Status.SUBMITTED)
        self.assertEqual(result.correct_count, 1)
        self.assertEqual(result.wrong_count, 0)
        self.assertEqual(result.blank_count, 1)
        self.assertEqual(result.score, first.points_correct)

    def test_deadline_finalization_scores_only_answers_already_saved(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال ذخیره‌شده پیش از پایان مهلت",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 3),
            )
        exam = Exam.objects.create(
            title="آزمون شبانه پایان مهلت با پاسخ جزئی",
            kind=Exam.Kind.NIGHT,
            duration_minutes=1,
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)
        attempt = start_attempt(exam.pk, self.user)
        attempt_question = attempt.questions.first()
        correct_option = attempt_question.options.get(is_correct=True)
        save_answer(attempt.pk, attempt_question.pk, correct_option.pk, self.user)

        from unittest.mock import patch
        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=61),
        ):
            result = finalize_attempt(attempt.pk, self.user, auto=True)

        self.assertEqual(result.status, ExamAttempt.Status.EXPIRED)
        self.assertEqual(result.correct_count, 1)
        self.assertEqual(result.wrong_count, 0)
        self.assertEqual(result.blank_count, 0)
        self.assertEqual(result.score, attempt_question.points_correct)

    def test_night_batch_sync_has_exactly_one_minute_grace(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال همگام‌سازی در مهلت یک‌دقیقه‌ای",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 2),
            )
        exam = Exam.objects.create(
            title="آزمون شبانه با مهلت همگام‌سازی",
            kind=Exam.Kind.NIGHT,
            duration_minutes=1,
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)
        attempt = start_attempt(exam.pk, self.user)
        attempt_question = attempt.questions.first()
        correct_option = attempt_question.options.get(is_correct=True)
        payload = [{
            "question_id": attempt_question.pk,
            "option_id": correct_option.pk,
        }]

        from unittest.mock import patch
        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=59),
        ):
            self.assertEqual(
                save_answers_batch(attempt.pk, payload, self.user),
                1,
            )

        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=61),
        ):
            with self.assertRaises(ValidationError):
                save_answers_batch(attempt.pk, payload, self.user)

    def test_auto_finalization_waits_until_sync_grace_ends(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال پایان مهلت همگام‌سازی",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        exam = Exam.objects.create(
            title="آزمون شبانه انتظار پس از پایان",
            kind=Exam.Kind.NIGHT,
            duration_minutes=1,
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)
        attempt = start_attempt(exam.pk, self.user)

        from unittest.mock import patch
        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=59),
        ):
            with self.assertRaises(ValidationError):
                finalize_attempt(attempt.pk, self.user, auto=True)

        with patch(
            "apps.exams.services.timezone.now",
            return_value=attempt.deadline_at + timedelta(seconds=61),
        ):
            result = finalize_attempt(attempt.pk, self.user, auto=True)
        self.assertEqual(result.status, ExamAttempt.Status.EXPIRED)

    def test_night_exam_can_attach_and_publish_a_draft_question(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال پیش‌نویس",
            status=Question.Status.DRAFT,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 3),
            )
        now = timezone.now()
        exam = Exam.objects.create(
            title="آزمون شبانه با سؤال پیش‌نویس",
            kind=Exam.Kind.NIGHT,
            starts_at=now + timedelta(minutes=5),
            ends_at=now + timedelta(minutes=35),
            counts_for_league=True,
        )
        item = ExamQuestion(exam=exam, question=question, position=1)
        item.full_clean()
        item.save()
        self.assertEqual(publish_exam(exam.pk).status, Exam.Status.PUBLISHED)

    def test_rejected_question_is_blocked_from_night_exam(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال ردشده",
            status=Question.Status.REJECTED,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        now = timezone.now()
        exam = Exam.objects.create(
            title="آزمون شبانه با سؤال ردشده",
            kind=Exam.Kind.NIGHT,
            starts_at=now + timedelta(minutes=5),
            ends_at=now + timedelta(minutes=35),
            counts_for_league=True,
        )
        item = ExamQuestion(exam=exam, question=question, position=1)
        with self.assertRaises(ValidationError):
            item.full_clean()
        with self.assertRaises(ValidationError):
            item.save()

    def test_night_exam_gives_each_participant_a_full_individual_deadline(self):
        now = timezone.now()
        second_user = User.objects.create_user("+989120000002", display_name="شرکت‌کننده دوم")
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال برای آزمون با مهلت شخصی",
            explanation="توضیح",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        exam = Exam.objects.create(
            title="آزمون شبانه با مهلت شخصی",
            kind=Exam.Kind.NIGHT,
            duration_minutes=30,
            starts_at=now - timedelta(minutes=10),
            ends_at=now + timedelta(hours=2),
            counts_for_league=True,
            requires_purchase=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)

        from unittest.mock import patch
        first_time = now
        second_time = now + timedelta(minutes=20)
        with patch("apps.exams.services.timezone.now", return_value=first_time):
            first = start_attempt(exam.pk, self.user)
        with patch("apps.exams.services.timezone.now", return_value=second_time):
            second = start_attempt(exam.pk, second_user)

        self.assertEqual(first.deadline_at, first_time + timedelta(minutes=30))
        self.assertEqual(second.deadline_at, second_time + timedelta(minutes=30))
        self.assertNotEqual(first.deadline_at, second.deadline_at)


    def test_existing_attempt_resumes_after_exam_admission_window_is_closed(self):
        now = timezone.now()
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال برای ادامه تلاش فعال",
            explanation="توضیح",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        question.status = Question.Status.PUBLISHED
        question.save(update_fields=["status"])
        exam = Exam.objects.create(
            title="آزمون زمان‌بندی‌شده با تلاش فعال",
            kind=Exam.Kind.DAILY,
            duration_minutes=30,
            starts_at=now - timedelta(minutes=10),
            ends_at=now - timedelta(minutes=1),
            counts_for_league=False,
            status=Exam.Status.DRAFT,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)
        active_attempt = ExamAttempt.objects.create(
            exam=exam,
            user=self.user,
            status=ExamAttempt.Status.IN_PROGRESS,
            started_at=now - timedelta(minutes=5),
            deadline_at=now + timedelta(minutes=10),
        )

        resumed = start_attempt(exam.pk, self.user)

        self.assertEqual(resumed.pk, active_attempt.pk)
        self.assertEqual(resumed.status, ExamAttempt.Status.IN_PROGRESS)

    def test_non_night_exam_also_allows_only_one_lifetime_attempt(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال آزمون روزانه با یک نوبت شرکت",
            explanation="توضیح",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        question.status = Question.Status.PUBLISHED
        question.save(update_fields=["status"])
        exam = Exam.objects.create(
            title="آزمون روزانه با یک نوبت شرکت",
            kind=Exam.Kind.DAILY,
            duration_minutes=30,
            max_attempts=5,
            counts_for_league=False,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)

        first = start_attempt(exam.pk, self.user)
        submitted = finalize_attempt(first.pk, self.user)
        self.assertEqual(submitted.status, ExamAttempt.Status.SUBMITTED)

        with self.assertRaises(ValidationError):
            start_attempt(exam.pk, self.user)

    def test_historical_expired_attempt_also_consumes_the_only_try(self):
        question = Question.objects.create(
            subject=Question.Subject.DIRECT_TAX,
            prompt="سؤال برای آزمون با سابقه تلاش منقضی",
            explanation="توضیح",
            status=Question.Status.PENDING,
            author=self.user,
        )
        for position in range(1, 5):
            QuestionOption.objects.create(
                question=question,
                position=position,
                text=f"گزینه {position}",
                is_correct=(position == 1),
            )
        question.status = Question.Status.PUBLISHED
        question.save(update_fields=["status"])
        exam = Exam.objects.create(
            title="آزمون با سابقه تلاش منقضی",
            kind=Exam.Kind.DAILY,
            duration_minutes=30,
            counts_for_league=False,
            status=Exam.Status.DRAFT,
        )
        ExamQuestion.objects.create(exam=exam, question=question, position=1)
        publish_exam(exam.pk)
        now = timezone.now()
        ExamAttempt.objects.create(
            exam=exam,
            user=self.user,
            status=ExamAttempt.Status.EXPIRED,
            started_at=now - timedelta(hours=2),
            deadline_at=now - timedelta(hours=1),
            submitted_at=now - timedelta(hours=1),
        )

        with self.assertRaises(ValidationError):
            start_attempt(exam.pk, self.user)


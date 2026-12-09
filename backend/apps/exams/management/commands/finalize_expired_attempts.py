from django.core.management.base import BaseCommand
from datetime import timedelta

from django.db.models import Q
from django.utils import timezone

from apps.exams.models import Exam, ExamAttempt
from apps.exams.services import NIGHT_SYNC_GRACE_SECONDS, finalize_attempt


class Command(BaseCommand):
    help = "Finalize exam attempts whose server-side deadline has passed."

    def handle(self, *args, **options):
        now = timezone.now()
        attempt_ids = list(
            ExamAttempt.objects.filter(
                status=ExamAttempt.Status.IN_PROGRESS,
            ).filter(
                (
                    Q(exam__kind=Exam.Kind.NIGHT)
                    & Q(deadline_at__lte=now - timedelta(seconds=NIGHT_SYNC_GRACE_SECONDS))
                )
                | (
                    ~Q(exam__kind=Exam.Kind.NIGHT)
                    & Q(deadline_at__lte=now)
                )
            ).order_by("deadline_at").values_list("id", flat=True)[:500]
        )
        finalized = 0
        for attempt_id in attempt_ids:
            attempt = ExamAttempt.objects.select_related("user", "exam").get(pk=attempt_id)
            finalize_attempt(
                attempt.pk,
                attempt.user,
                auto=(attempt.exam.kind == Exam.Kind.NIGHT),
            )
            finalized += 1
        self.stdout.write(self.style.SUCCESS(f"Finalized {finalized} expired attempt(s)."))

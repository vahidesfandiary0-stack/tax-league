from datetime import timedelta

from django.core.management.base import BaseCommand, CommandError
from django.db.models import Q
from django.utils import timezone
from django.utils.dateparse import parse_datetime

from apps.exams.models import Exam, ExamAttempt
from apps.exams.services import NIGHT_SYNC_GRACE_SECONDS, finalize_attempt


class Command(BaseCommand):
    help = "Finalize exam attempts whose server-side deadline has passed."

    def add_arguments(self, parser):
        parser.add_argument(
            "--deadline-after",
            required=True,
            help="Only process attempts whose deadline is at or after this timezone-aware ISO-8601 timestamp.",
        )

    def handle(self, *args, **options):
        cutoff = parse_datetime(options["deadline_after"])
        if cutoff is None or timezone.is_naive(cutoff):
            raise CommandError(
                "--deadline-after must be a timezone-aware ISO-8601 timestamp."
            )
        now = timezone.now()
        if cutoff >= now:
            raise CommandError("--deadline-after must be earlier than the current time.")

        attempt_ids = list(
            ExamAttempt.objects.filter(
                status=ExamAttempt.Status.IN_PROGRESS,
                deadline_at__gte=cutoff,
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

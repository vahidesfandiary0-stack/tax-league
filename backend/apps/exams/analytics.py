from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.exams.models import AttemptQuestion, ExamAttempt
from apps.subscriptions.models import UserSubscription


class PremiumAnalyticsLabView(APIView):
    """Subscriber-only personal analytics derived from the user's finalized attempts."""

    permission_classes = [IsAuthenticated]

    def get(self, request):
        now = timezone.now()
        active = UserSubscription.objects.filter(
            user=request.user,
            status=UserSubscription.Status.ACTIVE,
            starts_at__lte=now,
            ends_at__gt=now,
        ).exists()
        if not active:
            return Response(
                {"detail": "مشاهده آزمایشگاه تحلیل عملکرد به اشتراک فعال نیاز دارد."},
                status=403,
            )

        attempts = list(
            ExamAttempt.objects.filter(
                user=request.user,
                status__in=[ExamAttempt.Status.SUBMITTED, ExamAttempt.Status.EXPIRED],
                submitted_at__isnull=False,
                score__isnull=False,
            ).select_related("exam").order_by("submitted_at", "id")
        )
        total = len(attempts)
        correct = sum(item.correct_count for item in attempts)
        wrong = sum(item.wrong_count for item in attempts)
        blank = sum(item.blank_count for item in attempts)
        answered = correct + wrong
        durations = [
            max(0, int((item.submitted_at - item.started_at).total_seconds()))
            for item in attempts
            if item.submitted_at and item.started_at and item.submitted_at >= item.started_at
        ]

        subject_stats = {}
        question_rows = AttemptQuestion.objects.filter(
            attempt__in=attempts
        ).select_related("answer__selected_option")
        for question in question_rows:
            key = question.subject or "نامشخص"
            bucket = subject_stats.setdefault(
                key, {"subject": key, "total": 0, "correct": 0, "wrong": 0, "blank": 0}
            )
            bucket["total"] += 1
            answer = getattr(question, "answer", None)
            selected = answer.selected_option if answer else None
            if selected is None:
                bucket["blank"] += 1
            elif selected.is_correct:
                bucket["correct"] += 1
            else:
                bucket["wrong"] += 1

        heatmap = []
        for bucket in subject_stats.values():
            attempted = bucket["correct"] + bucket["wrong"]
            bucket["accuracy_percent"] = (
                round(bucket["correct"] * 100 / attempted, 1) if attempted else None
            )
            heatmap.append(bucket)
        heatmap.sort(key=lambda row: (row["accuracy_percent"] is None, row["accuracy_percent"] or 0))

        trend = []
        for item in attempts[-10:]:
            answered_count = item.correct_count + item.wrong_count
            trend.append({
                "submitted_at": item.submitted_at.isoformat(),
                "exam_title": item.exam.title,
                "score": item.score,
                "correct": item.correct_count,
                "wrong": item.wrong_count,
                "blank": item.blank_count,
                "accuracy_percent": round(item.correct_count * 100 / answered_count, 1) if answered_count else None,
                "duration_seconds": max(0, int((item.submitted_at - item.started_at).total_seconds())),
            })

        return Response({
            "sample_size": total,
            "data_sufficiency": "insufficient" if total < 3 else "limited" if total < 5 else "usable",
            "metrics": {
                "average_score": round(sum(item.score for item in attempts) / total, 1) if total else None,
                "accuracy_percent": round(correct * 100 / answered, 1) if answered else None,
                "correct": correct,
                "wrong": wrong,
                "blank": blank,
                "average_attempt_duration_seconds": round(sum(durations) / len(durations)) if durations else None,
            },
            "trend": trend,
            "subject_heatmap": heatmap,
            "limitations": [
                "تحلیل بر اساس آزمون‌های نهایی‌شده همین کاربر است.",
                "زمان کل آزمون از فاصله شروع تا ثبت نهایی محاسبه شده و معادل زمان فعال پاسخ‌گویی نیست.",
                "زمان اختصاص‌یافته به هر سؤال و میزان اطمینان پاسخ ثبت نشده؛ بنابراین تحلیل سرعت سؤال‌به‌سؤال و اعتماد به پاسخ فعلاً قابل ارائه نیست.",
                "با کمتر از سه آزمون، داده برای تشخیص روند یا پیش‌بینی آمادگی کافی نیست.",
            ],
            "league_score_impact": False,
        })

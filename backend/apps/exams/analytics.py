from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.exams.models import AttemptQuestion, ExamAttempt
from apps.exams.serializers import normalize_option_text, premium_analysis_is_publishable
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
        question_time_values = []
        confidence_stats = {str(level): {"correct": 0, "wrong": 0, "total": 0} for level in range(1, 6)}
        question_rows = AttemptQuestion.objects.filter(
            attempt__in=attempts
        ).select_related("answer__selected_option")
        for question in question_rows:
            key = question.subject or "نامشخص"
            bucket = subject_stats.setdefault(
                key, {
                    "subject": key, "total": 0, "correct": 0, "wrong": 0, "blank": 0,
                    "time_total_seconds": 0, "timed_question_count": 0,
                }
            )
            bucket["total"] += 1
            answer = getattr(question, "answer", None)
            selected = answer.selected_option if answer else None
            if answer and answer.time_spent_seconds > 0:
                question_time_values.append(answer.time_spent_seconds)
                bucket["time_total_seconds"] += answer.time_spent_seconds
                bucket["timed_question_count"] += 1
            if selected is None:
                bucket["blank"] += 1
            elif selected.is_correct:
                bucket["correct"] += 1
            else:
                bucket["wrong"] += 1
            if answer and selected is not None and answer.confidence_level in range(1, 6):
                confidence = confidence_stats[str(answer.confidence_level)]
                confidence["total"] += 1
                confidence["correct" if selected.is_correct else "wrong"] += 1

        for confidence in confidence_stats.values():
            confidence["accuracy_percent"] = (
                round(confidence["correct"] * 100 / confidence["total"], 1)
                if confidence["total"] else None
            )
        high_confidence_wrong = sum(
            confidence_stats[str(level)]["wrong"] for level in (4, 5)
        )
        low_confidence_correct = sum(
            confidence_stats[str(level)]["correct"] for level in (1, 2)
        )

        overall_average_question_time = (
            sum(question_time_values) / len(question_time_values)
            if question_time_values else None
        )
        heatmap = []
        for bucket in subject_stats.values():
            attempted = bucket["correct"] + bucket["wrong"]
            bucket["accuracy_percent"] = (
                round(bucket["correct"] * 100 / attempted, 1) if attempted else None
            )
            bucket["average_time_seconds"] = (
                round(bucket["time_total_seconds"] / bucket["timed_question_count"], 1)
                if bucket["timed_question_count"] else None
            )
            # Compare a topic only with this user's own observed timing history.
            # The comparison is descriptive, not a claim that faster is better.
            if (
                overall_average_question_time is not None
                and len(question_time_values) >= 5
                and bucket["timed_question_count"] >= 3
            ):
                relative_change = (
                    bucket["average_time_seconds"] / overall_average_question_time - 1
                ) * 100
                bucket["personal_timing_comparison"] = {
                    "status": (
                        "above_personal_average" if relative_change > 15
                        else "below_personal_average" if relative_change < -15
                        else "near_personal_average"
                    ),
                    "difference_percent": round(relative_change, 1),
                    "topic_timed_answers": bucket["timed_question_count"],
                    "overall_timed_answers": len(question_time_values),
                    "baseline_seconds": round(overall_average_question_time, 1),
                    "interpretation": (
                        "مقایسه صرفاً با میانگین زمان ثبت‌شده خودتان است؛ "
                        "زمان کمتر به‌تنهایی به معنای عملکرد بهتر نیست و باید کنار دقت بررسی شود."
                    ),
                }
            else:
                bucket["personal_timing_comparison"] = {
                    "status": "insufficient_data",
                    "topic_timed_answers": bucket["timed_question_count"],
                    "overall_timed_answers": len(question_time_values),
                    "minimum_topic_timed_answers": 3,
                    "minimum_overall_timed_answers": 5,
                }
            # Keep raw accumulators out of the public report.
            bucket.pop("time_total_seconds")
            heatmap.append(bucket)
        heatmap.sort(key=lambda row: (row["accuracy_percent"] is None, row["accuracy_percent"] or 0))

        # Question-level coaching is included only in this subscriber-only endpoint.
        # Show a bounded recent sample and only expose approved, complete premium content.
        question_insights = []
        detailed_rows = (
            AttemptQuestion.objects.filter(attempt__in=attempts)
            .select_related("attempt__exam", "answer__selected_option")
            .prefetch_related("options")
            .order_by("-attempt__submitted_at", "-attempt_id", "position")[:30]
        )
        for question in detailed_rows:
            options = list(question.options.all())
            answer = getattr(question, "answer", None)
            selected = answer.selected_option if answer else None
            correct_option = next((option for option in options if option.is_correct), None)
            premium_ready = premium_analysis_is_publishable(question)
            premium = question.premium_analysis if premium_ready else {}
            notes = {}
            for note in premium.get("option_analyses", []):
                if isinstance(note, dict):
                    option_text = normalize_option_text(note.get("option_text"))
                    analysis = str(note.get("analysis") or "").strip()
                    if option_text and analysis:
                        notes[option_text] = analysis
            question_insights.append({
                "exam_title": question.attempt.exam.title,
                "position": question.position,
                "subject": question.subject,
                "prompt": question.prompt,
                "response_status": (
                    "unanswered" if selected is None
                    else "correct" if selected.is_correct else "incorrect"
                ),
                "selected_option_text": selected.text if selected else None,
                "correct_option_text": correct_option.text if correct_option else None,
                "time_spent_seconds": answer.time_spent_seconds if answer else None,
                "confidence_level": answer.confidence_level if answer else None,
                "explanation": question.explanation,
                "source_reference": question.source_reference,
                "options": [{
                    "text": option.text,
                    "is_correct": option.is_correct,
                    "analysis": notes.get(normalize_option_text(option.text)) if premium_ready else None,
                } for option in options],
                "premium_analysis_available": premium_ready,
                "premium_analysis": premium if premium_ready else None,
            })

        # Descriptive topic diagnosis only: require a small minimum sample and
        # never infer a legal/calculation/carelessness error type from accuracy.
        minimum_topic_answers = 3
        strengths = []
        weaknesses = []
        roadmap = []
        for bucket in heatmap:
            answered_in_topic = bucket["correct"] + bucket["wrong"]
            accuracy = bucket["accuracy_percent"]
            if answered_in_topic < minimum_topic_answers or accuracy is None:
                continue
            if accuracy >= 85:
                strengths.append({
                    "subject": bucket["subject"],
                    "accuracy_percent": accuracy,
                    "answered": answered_in_topic,
                })
            elif accuracy < 60:
                weaknesses.append({
                    "subject": bucket["subject"],
                    "accuracy_percent": accuracy,
                    "answered": answered_in_topic,
                    "priority": "high" if accuracy < 40 else "normal",
                })
                roadmap.append({
                    "subject": bucket["subject"],
                    "priority": "high" if accuracy < 40 else "normal",
                    "basis": "low_observed_accuracy",
                    "accuracy_percent": accuracy,
                    "answered": answered_in_topic,
                    "recommendation": "مرور منبع معتبر مبحث و سپس تمرین هدفمند و بازآزمایی؛ نوع خطا از داده فعلی قابل تشخیص نیست.",
                })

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
                "average_question_time_seconds": round(sum(question_time_values) / len(question_time_values), 1) if question_time_values else None,
            },
            "trend": trend,
            "subject_heatmap": heatmap,
            "question_insights": question_insights,
            "topic_diagnosis": {
                "minimum_answers_per_subject": minimum_topic_answers,
                "strengths": strengths,
                "weaknesses": weaknesses,
                "interpretation": "این دسته‌بندی توصیفی و مبتنی بر دقت مشاهده‌شده است؛ علت علمی، محاسباتی، حقوقی یا بی‌دقتی بدون داده برچسب‌گذاری‌شده تعیین نمی‌شود.",
            },
            "personal_roadmap": {
                "items": roadmap,
                "status": "available" if roadmap else "insufficient_or_no_weak_topic",
            },
            "readiness_forecast": {
                "status": "not_available",
                "estimate": None,
                "confidence": None,
                "reason": "مدل پیش‌بینی آمادگی هنوز با داده‌های معتبر کالیبره و اعتبارسنجی نشده است؛ از ارائه عدد حدسی خودداری می‌شود.",
            },
            "confidence_calibration": confidence_stats,
            "confidence_insights": {
                "high_confidence_wrong": high_confidence_wrong,
                "low_confidence_correct": low_confidence_correct,
            },
            "limitations": [
                "تحلیل بر اساس آزمون‌های نهایی‌شده همین کاربر است.",
                "زمان کل آزمون از فاصله شروع تا ثبت نهایی محاسبه شده و معادل زمان فعال پاسخ‌گویی نیست.",
                "زمان سؤال و میزان اطمینان فقط از زمان استقرار نسخه جدید و در صورت ارسال این داده‌ها توسط برنامه قابل تحلیل است؛ سوابق قدیمی فاقد این اطلاعات هستند.",
                "زمان هر سؤال مدت تقریبی حضور صفحه سؤال در برنامه است و ممکن است وقفه یا زمان پس‌زمینه را نیز شامل شود؛ آن را زمان فعال ذهنی پاسخ‌گویی تلقی نکنید.",
                "با کمتر از سه آزمون، داده برای تشخیص روند یا پیش‌بینی آمادگی کافی نیست.",
            ],
            "league_score_impact": False,
        })

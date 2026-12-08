from django.utils import timezone
import unicodedata
from apps.subscriptions.models import UserSubscription
from rest_framework import serializers

from .models import AttemptAnswer, AttemptQuestion, Exam, ExamAttempt


PREMIUM_REQUIRED_FIELDS = (
    "trap_analysis",
    "solving_technique",
    "option_analysis",
    "golden_points",
    "fast_solution",
    "similar_exercise",
    "learning_summary",
)


def normalize_option_text(value):
    return unicodedata.normalize("NFC", str(value or "")).strip()


def premium_analysis_is_publishable(question):
    premium = question.premium_analysis
    if not isinstance(premium, dict) or premium.get("is_ready") is not True:
        return False
    if any(not str(premium.get(field) or "").strip() for field in PREMIUM_REQUIRED_FIELDS):
        return False
    if not question.explanation.strip() or not question.source_reference.strip():
        return False
    options = list(question.options.all())
    if len(options) != 4 or sum(1 for option in options if option.is_correct) != 1:
        return False

    expected = [normalize_option_text(option.text) for option in options]
    if any(not value for value in expected) or len(set(expected)) != 4:
        return False
    notes = premium.get("option_analyses")
    if not isinstance(notes, list) or len(notes) != 4:
        return False
    supplied = {}
    for note in notes:
        if not isinstance(note, dict):
            return False
        option_text = normalize_option_text(note.get("option_text"))
        analysis = normalize_option_text(note.get("analysis"))
        if not option_text or not analysis or option_text in supplied:
            return False
        supplied[option_text] = analysis
    return set(supplied) == set(expected)


class ExamListSerializer(serializers.ModelSerializer):
    question_count = serializers.IntegerField(source="exam_questions.count", read_only=True)
    server_now = serializers.SerializerMethodField()

    def get_server_now(self, obj):
        return timezone.now().isoformat()

    class Meta:
        model = Exam
        fields = ["id", "title", "kind", "description", "duration_minutes", "starts_at", "ends_at", "question_count", "counts_for_league", "server_now"]


class AttemptOptionSerializer(serializers.Serializer):
    id = serializers.IntegerField()
    position = serializers.IntegerField()
    text = serializers.CharField()


class AttemptQuestionSerializer(serializers.ModelSerializer):
    options = serializers.SerializerMethodField()
    selected_option_id = serializers.SerializerMethodField()
    time_spent_seconds = serializers.SerializerMethodField()
    confidence_level = serializers.SerializerMethodField()

    class Meta:
        model = AttemptQuestion
        fields = [
            "id", "position", "prompt", "subject", "options",
            "selected_option_id", "time_spent_seconds", "confidence_level",
        ]

    def get_options(self, obj):
        return AttemptOptionSerializer(obj.options.all(), many=True).data

    def get_selected_option_id(self, obj):
        answer = getattr(obj, "answer", None)
        return answer.selected_option_id if answer else None

    def get_time_spent_seconds(self, obj):
        answer = getattr(obj, "answer", None)
        return answer.time_spent_seconds if answer else 0

    def get_confidence_level(self, obj):
        answer = getattr(obj, "answer", None)
        return answer.confidence_level if answer else None


class AttemptSerializer(serializers.ModelSerializer):
    questions = AttemptQuestionSerializer(many=True, read_only=True)
    exam_kind = serializers.CharField(source="exam.kind", read_only=True)
    server_now = serializers.SerializerMethodField()

    def get_server_now(self, obj):
        return timezone.now().isoformat()

    class Meta:
        model = ExamAttempt
        fields = [
            "id", "exam", "exam_kind", "status", "started_at",
            "deadline_at", "server_now", "questions",
        ]


class AnswerInputSerializer(serializers.Serializer):
    question_id = serializers.IntegerField()
    option_id = serializers.IntegerField(required=False, allow_null=True)
    time_spent_seconds = serializers.IntegerField(min_value=0, max_value=86400, required=False)
    confidence_level = serializers.IntegerField(min_value=1, max_value=5, required=False, allow_null=True)


class AnswerBatchInputSerializer(serializers.Serializer):
    answers = AnswerInputSerializer(many=True, allow_empty=False, max_length=100)


class ResultSerializer(serializers.ModelSerializer):
    question_reviews = serializers.SerializerMethodField()

    class Meta:
        model = ExamAttempt
        fields = ["id", "status", "score", "correct_count", "wrong_count", "blank_count", "submitted_at", "question_reviews"]

    def get_question_reviews(self, obj):
        if obj.status not in (ExamAttempt.Status.SUBMITTED, ExamAttempt.Status.EXPIRED):
            return []
        now = timezone.now()
        is_subscriber = UserSubscription.objects.filter(
            user=obj.user,
            status=UserSubscription.Status.ACTIVE,
            starts_at__lte=now,
            ends_at__gt=now,
        ).exists()
        reviews = []
        questions = list(
            obj.questions.prefetch_related("options", "answer__selected_option")
        )
        subjects = {question.subject for question in questions if question.subject}
        historical_timing = {}
        if is_subscriber and obj.submitted_at and subjects:
            prior_timing_rows = AttemptQuestion.objects.filter(
                attempt__user=obj.user,
                attempt__status__in=[
                    ExamAttempt.Status.SUBMITTED,
                    ExamAttempt.Status.EXPIRED,
                ],
                attempt__submitted_at__lt=obj.submitted_at,
                subject__in=subjects,
                answer__time_spent_seconds__gt=0,
            ).values_list("subject", "answer__time_spent_seconds")
            for subject, seconds in prior_timing_rows:
                historical_timing.setdefault(subject, []).append(seconds)

        for question in questions:
            answer = getattr(question, "answer", None)
            selected = answer.selected_option if answer else None
            premium_ready = is_subscriber and premium_analysis_is_publishable(question)
            options = []
            for option in question.options.all():
                row = {
                    "id": option.pk, "position": option.position, "text": option.text,
                    "is_correct": option.is_correct,
                    "selected": bool(selected and selected.pk == option.pk),
                }
                if premium_ready:
                    premium = question.premium_analysis or {}
                    option_notes = premium.get("option_analyses", [])
                    if isinstance(option_notes, list):
                        for note in option_notes:
                            if not isinstance(note, dict):
                                continue
                            note_text = normalize_option_text(note.get("option_text"))
                            note_analysis = normalize_option_text(note.get("analysis"))
                            if note_text and note_text == normalize_option_text(option.text) and note_analysis:
                                row["premium_analysis"] = note_analysis
                                break
                options.append(row)
            item = {
                "id": question.pk, "position": question.position, "prompt": question.prompt,
                "explanation": question.explanation, "source_reference": question.source_reference,
                "options": options,
            }
            # Personalized signals are derived only from this user's saved answer.
            # They are never exposed in the free result payload.
            if is_subscriber:
                confidence = answer.confidence_level if answer else None
                is_correct = selected.is_correct if selected else None
                confidence_signal = None
                if confidence in (4, 5) and is_correct is False:
                    confidence_signal = "high_confidence_incorrect"
                elif confidence in (1, 2) and is_correct is True:
                    confidence_signal = "low_confidence_correct"
                elif confidence is not None and is_correct is not None:
                    confidence_signal = "calibrated_or_neutral"
                item["personal_analysis"] = {
                    "response_status": (
                        "unanswered" if selected is None
                        else "correct" if is_correct
                        else "incorrect"
                    ),
                    "selected_option_id": selected.pk if selected else None,
                    "time_spent_seconds": answer.time_spent_seconds if answer else None,
                    "confidence_level": confidence,
                    "confidence_signal": confidence_signal,
                    "time_measurement_note": (
                        "زمان ثبت‌شده تقریبی است و ممکن است وقفه یا زمان پس‌زمینه را نیز شامل شود."
                        if answer and answer.time_spent_seconds > 0 else
                        "برای این سؤال داده زمانی ثبت نشده است."
                    ),
                    "historical_topic_timing": self._historical_topic_timing(
                        question.subject,
                        answer.time_spent_seconds if answer else None,
                        historical_timing.get(question.subject, []),
                    ),
                }
            if premium_ready:
                item["premium_analysis"] = question.premium_analysis
            reviews.append(item)
        return reviews


    @staticmethod
    def _historical_topic_timing(subject, current_seconds, prior_seconds):
        # Only prior finalized attempts are used. The current attempt is never
        # part of its own baseline, and no generic target speed is fabricated.
        if not subject or not current_seconds or current_seconds <= 0 or len(prior_seconds) < 5:
            return {
                "status": "insufficient_data",
                "prior_timed_answers": len(prior_seconds),
                "minimum_prior_timed_answers": 5,
            }
        baseline = sum(prior_seconds) / len(prior_seconds)
        difference = (current_seconds / baseline - 1) * 100 if baseline else 0
        return {
            "status": (
                "above_personal_average" if difference > 15
                else "below_personal_average" if difference < -15
                else "near_personal_average"
            ),
            "current_seconds": current_seconds,
            "prior_average_seconds": round(baseline, 1),
            "difference_percent": round(difference, 1),
            "prior_timed_answers": len(prior_seconds),
            "interpretation": (
                "مقایسه با میانگین زمان پاسخ‌های قبلی خودتان در همین مبحث است؛ "
                "زمان کمتر به‌تنهایی به معنای پاسخ بهتر نیست و باید کنار درستی پاسخ سنجیده شود."
            ),
        }


class ResultListSerializer(serializers.ModelSerializer):
    exam_title = serializers.CharField(source="exam.title", read_only=True)
    counts_for_league = serializers.BooleanField(source="exam.counts_for_league", read_only=True)

    class Meta:
        model = ExamAttempt
        fields = [
            "id", "exam", "exam_title", "counts_for_league", "status", "score",
            "correct_count", "wrong_count", "blank_count", "submitted_at",
        ]

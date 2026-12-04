from django.utils import timezone
from apps.subscriptions.models import UserSubscription
from rest_framework import serializers

from .models import AttemptAnswer, AttemptQuestion, Exam, ExamAttempt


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

    class Meta:
        model = ExamAttempt
        fields = ["id", "exam", "status", "started_at", "deadline_at", "questions"]


class AnswerInputSerializer(serializers.Serializer):
    question_id = serializers.IntegerField()
    option_id = serializers.IntegerField(required=False, allow_null=True)
    time_spent_seconds = serializers.IntegerField(min_value=0, max_value=86400, required=False)
    confidence_level = serializers.IntegerField(min_value=1, max_value=5, required=False, allow_null=True)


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
        for question in obj.questions.prefetch_related("options", "answer__selected_option"):
            answer = getattr(question, "answer", None)
            selected = answer.selected_option if answer else None
            options = []
            for option in question.options.all():
                row = {
                    "id": option.pk, "position": option.position, "text": option.text,
                    "is_correct": option.is_correct,
                    "selected": bool(selected and selected.pk == option.pk),
                }
                if is_subscriber and (question.premium_analysis or {}).get("is_ready", False):
                    premium = question.premium_analysis or {}
                    option_notes = premium.get("option_analyses", [])
                    if isinstance(option_notes, list):
                        for note in option_notes:
                            if not isinstance(note, dict):
                                continue
                            note_text = str(note.get("option_text") or "").strip()
                            note_analysis = str(note.get("analysis") or "").strip()
                            if note_text and note_text == option.text.strip() and note_analysis:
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
                }
            if is_subscriber and (question.premium_analysis or {}).get("is_ready", False):
                item["premium_analysis"] = question.premium_analysis
            reviews.append(item)
        return reviews


class ResultListSerializer(serializers.ModelSerializer):
    exam_title = serializers.CharField(source="exam.title", read_only=True)
    counts_for_league = serializers.BooleanField(source="exam.counts_for_league", read_only=True)

    class Meta:
        model = ExamAttempt
        fields = [
            "id", "exam", "exam_title", "counts_for_league", "status", "score",
            "correct_count", "wrong_count", "blank_count", "submitted_at",
        ]

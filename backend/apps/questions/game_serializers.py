from rest_framework import serializers

from .models import Question, QuestionOption


class GameQuestionOptionSerializer(serializers.ModelSerializer):
    class Meta:
        model = QuestionOption
        fields = ["id", "position", "text", "is_correct"]


class GameQuestionSerializer(serializers.ModelSerializer):
    options = GameQuestionOptionSerializer(many=True, read_only=True)

    class Meta:
        model = Question
        fields = [
            "id", "subject", "difficulty", "prompt", "options",
            "explanation", "source_reference", "version",
        ]

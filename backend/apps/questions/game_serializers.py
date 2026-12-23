from rest_framework import serializers

from .models import Question, QuestionOption


class GameQuestionOptionSerializer(serializers.ModelSerializer):
    class Meta:
        model = QuestionOption
        fields = ["id", "position", "text"]


class GameQuestionSerializer(serializers.ModelSerializer):
    options = GameQuestionOptionSerializer(many=True, read_only=True)

    class Meta:
        model = Question
        fields = [
            "id", "subject", "difficulty", "prompt", "options",
            "version", "source_reference",
        ]


class GameAnswerSerializer(serializers.Serializer):
    option_id = serializers.IntegerField(min_value=1)

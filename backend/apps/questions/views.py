from rest_framework.generics import ListAPIView, RetrieveAPIView
from rest_framework.permissions import IsAuthenticated

from .models import Question, QuestionRevision
from .serializers import PublicQuestionSerializer
from .game_serializers import GameQuestionSerializer


class PublishedQuestionQuerysetMixin:
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        return Question.objects.filter(status=Question.Status.PUBLISHED).prefetch_related("options")


class PublishedQuestionListView(PublishedQuestionQuerysetMixin, ListAPIView):
    serializer_class = PublicQuestionSerializer
    filterset_fields = ["subject", "difficulty"]


class PublishedQuestionDetailView(PublishedQuestionQuerysetMixin, RetrieveAPIView):
    serializer_class = PublicQuestionSerializer


from django.shortcuts import get_object_or_404
from rest_framework import generics, status
from rest_framework.exceptions import ValidationError as APIValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from .game_serializers import GameAnswerSerializer

from .serializers import DesignerQuestionSerializer, QuestionRevisionSerializer
from .services import submit_for_review


class DesignerQuestionListCreateView(generics.ListCreateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = DesignerQuestionSerializer

    def get_queryset(self):
        return Question.objects.filter(author=self.request.user).prefetch_related("options", "revisions")


class DesignerQuestionDetailView(generics.RetrieveUpdateAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = DesignerQuestionSerializer
    lookup_url_kwarg = "question_id"

    def get_queryset(self):
        return Question.objects.filter(author=self.request.user).prefetch_related("options", "revisions")


class DesignerQuestionSubmitView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, question_id):
        question = get_object_or_404(Question, pk=question_id, author=request.user)
        try:
            question = submit_for_review(question.pk, request.user)
        except Exception as exc:
            raise APIValidationError(str(exc)) from exc
        return Response(DesignerQuestionSerializer(question).data, status=status.HTTP_200_OK)


class DesignerQuestionRevisionListView(generics.ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = QuestionRevisionSerializer

    def get_queryset(self):
        return QuestionRevision.objects.filter(question__author=self.request.user, question_id=self.kwargs["question_id"]).select_related("changed_by")


class GameQuestionListView(PublishedQuestionQuerysetMixin, ListAPIView):
    """Limited batch of currently valid, published questions for standalone games."""
    pagination_class = None

    def _limit(self):
        try:
            requested = int(self.request.query_params.get("limit", "10"))
        except (TypeError, ValueError):
            requested = 10
        return max(1, min(requested, 10))

    def get_queryset(self):
        from django.db.models import Q
        from django.utils import timezone
        today = timezone.localdate()
        queryset = super().get_queryset().filter(
            Q(valid_from__isnull=True) | Q(valid_from__lte=today),
            Q(valid_until__isnull=True) | Q(valid_until__gte=today),
        )
        subject = self.request.query_params.get("subject")
        if subject:
            queryset = queryset.filter(subject=subject)
        return queryset.order_by("?")[:self._limit()]

    def get_serializer_class(self):
        from .game_serializers import GameQuestionSerializer
        return GameQuestionSerializer


class GameQuestionAnswerView(APIView):
    """Grade a game answer server-side; never expose correctness in question payloads."""
    permission_classes = [IsAuthenticated]

    def post(self, request, question_id):
        from django.db.models import Q
        from django.utils import timezone
        from .models import QuestionOption

        serializer = GameAnswerSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        today = timezone.localdate()
        question = get_object_or_404(
            Question.objects.filter(
                status=Question.Status.PUBLISHED,
            ).filter(
                Q(valid_from__isnull=True) | Q(valid_from__lte=today),
                Q(valid_until__isnull=True) | Q(valid_until__gte=today),
            ),
            pk=question_id,
        )
        option = get_object_or_404(
            QuestionOption.objects.filter(question=question),
            pk=serializer.validated_data["option_id"],
        )
        correct_option = question.options.filter(is_correct=True).first()
        if correct_option is None:
            raise APIValidationError("برای این سؤال پاسخ صحیح معتبری ثبت نشده است.")
        return Response({
            "is_correct": option.is_correct,
            "correct_option_id": correct_option.pk,
            "explanation": question.explanation,
            "source_reference": question.source_reference,
            "question_version": question.version,
        }, status=status.HTTP_200_OK)

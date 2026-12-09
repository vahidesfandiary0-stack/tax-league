from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import status
from rest_framework.exceptions import ValidationError
from rest_framework.generics import ListAPIView, RetrieveAPIView
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .focus import get_exam_focus_state
from .models import Exam, ExamAttempt
from .serializers import (
    AnswerInputSerializer, AnswerBatchInputSerializer, AttemptSerializer,
    ExamListSerializer, ResultSerializer, ResultListSerializer,
)
from .services import finalize_attempt, save_answer, save_answers_batch, start_attempt


def service_error(exc):
    return ValidationError({"detail": exc.messages if hasattr(exc, "messages") else str(exc)})


class ExamFocusStatusView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        focus = get_exam_focus_state()
        return Response({
            **focus,
            "message": (
                "حالت تمرکز آزمون فعال است؛ فقط امکانات ضروری آزمون در دسترس هستند."
                if focus["active"] else
                "همه امکانات سامانه در دسترس هستند."
            ),
        })


class ExamListView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = ExamListSerializer

    def get_queryset(self):
        # Never expose empty exams to participants. A completed attempt consumes
        # the user's only try for every exam kind; active attempts remain visible
        # so the participant can resume the same attempt.
        return Exam.objects.filter(
            status=Exam.Status.PUBLISHED,
            exam_questions__isnull=False,
        ).exclude(
            attempts__user=self.request.user,
            attempts__status__in=[
                ExamAttempt.Status.SUBMITTED,
                ExamAttempt.Status.EXPIRED,
            ],
        ).prefetch_related("exam_questions").distinct()


class StartAttemptView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, exam_id):
        try:
            attempt = start_attempt(exam_id, request.user)
        except (DjangoValidationError, Exam.DoesNotExist) as exc:
            raise service_error(exc)
        if attempt.status != ExamAttempt.Status.IN_PROGRESS:
            return Response(
                {"detail": "این آزمون قبلاً انجام شده و امکان شرکت مجدد وجود ندارد."},
                status=status.HTTP_409_CONFLICT,
            )
        return Response(AttemptSerializer(attempt).data, status=status.HTTP_200_OK)


class AnswerView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, attempt_id):
        serializer = AnswerInputSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            save_answer(
                attempt_id, serializer.validated_data["question_id"],
                serializer.validated_data.get("option_id"), request.user,
                time_spent_seconds=serializer.validated_data.get("time_spent_seconds"),
                confidence_level=serializer.validated_data.get("confidence_level"),
            )
        except (DjangoValidationError, ExamAttempt.DoesNotExist) as exc:
            raise service_error(exc)
        return Response({"saved": True})




class BatchAnswerView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, attempt_id):
        serializer = AnswerBatchInputSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        try:
            saved_count = save_answers_batch(
                attempt_id, serializer.validated_data["answers"], request.user
            )
        except (DjangoValidationError, ExamAttempt.DoesNotExist) as exc:
            raise service_error(exc)
        return Response({"saved": True, "saved_count": saved_count})


class FinalizeView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, attempt_id):
        try:
            attempt = finalize_attempt(
                attempt_id, request.user,
                auto=bool(request.data.get("auto", False)),
            )
        except (DjangoValidationError, ExamAttempt.DoesNotExist) as exc:
            raise service_error(exc)
        return Response(ResultSerializer(attempt).data)


class ResultView(RetrieveAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = ResultSerializer
    lookup_url_kwarg = "attempt_id"

    def get_queryset(self):
        return ExamAttempt.objects.filter(user=self.request.user, status=ExamAttempt.Status.SUBMITTED)


class MyResultsView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = ResultListSerializer

    def get_queryset(self):
        return ExamAttempt.objects.filter(
            user=self.request.user,
            status=ExamAttempt.Status.SUBMITTED,
        ).select_related("exam").order_by("-submitted_at")

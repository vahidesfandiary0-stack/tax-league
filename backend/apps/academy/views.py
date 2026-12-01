import uuid
from django.db import transaction
from django.db.models import Prefetch
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied
from rest_framework.generics import ListAPIView
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.subscriptions.models import UserSubscription
from .models import (
    AcademyContent, AcademyQuizAnswer, AcademyQuizAttempt, AcademyQuizQuestion,
    Course, Lesson, Section,
)

from .serializers import (
    AcademyContentDetailSerializer,
    AcademyContentListSerializer,
    CourseSerializer,
    LessonSerializer,
)


def has_active_subscription(user):
    now = timezone.now()
    return UserSubscription.objects.filter(
        user=user,
        status=UserSubscription.Status.ACTIVE,
        starts_at__lte=now,
        ends_at__gt=now,
    ).exists()


def section_access_allowed(user, section):
    if section.access_level == Section.AccessLevel.FREE:
        return True
    return has_active_subscription(user)


class CourseListView(ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = CourseSerializer

    def get_queryset(self):
        return Course.objects.filter(
            is_published=True,
            sections__is_published=True,
        ).distinct().prefetch_related(
            Prefetch("sections", queryset=Section.objects.filter(is_published=True))
        )


class CourseDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, slug):
        course = get_object_or_404(
            Course.objects.prefetch_related("sections"),
            slug=slug,
            is_published=True,
        )
        sections = course.sections.filter(is_published=True)
        return Response({
            "id": course.id,
            "title": course.title,
            "slug": course.slug,
            "description": course.description,
            "cover_image_url": course.cover_image_url,
            "sections": [{
                "id": str(section.id),
                "title": section.title,
                "description": section.description,
                "access_level": section.access_level,
                "position": section.position,
                "locked": not section_access_allowed(request.user, section),
            } for section in sections],
        })


class SectionLessonsView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, section_id):
        section = get_object_or_404(
            Section.objects.select_related("course"),
            id=section_id,
            is_published=True,
            course__is_published=True,
        )
        if not section_access_allowed(request.user, section):
            return Response(
                {"detail": "برای مشاهده این بخش، اشتراک فعال لازم است."},
                status=403,
            )
        lessons = Lesson.objects.filter(section=section, is_published=True)
        return Response({
            "section": {
                "id": str(section.id),
                "title": section.title,
                "access_level": section.access_level,
            },
            "lessons": LessonSerializer(lessons, many=True).data,
        })


class LessonDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, lesson_id):
        lesson = get_object_or_404(
            Lesson.objects.select_related("section", "section__course"),
            id=lesson_id,
            is_published=True,
            section__is_published=True,
            section__course__is_published=True,
        )
        if not section_access_allowed(request.user, lesson.section):
            return Response(
                {"detail": "برای مشاهده این درس، اشتراک فعال لازم است."},
                status=403,
            )
        return Response(LessonSerializer(lesson).data)


class AcademyContentListView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        active = has_active_subscription(request.user)
        queryset = AcademyContent.objects.filter(is_active=True, review_status=AcademyContent.ReviewStatus.APPROVED)
        serializer = AcademyContentListSerializer(
            queryset, many=True, context={"has_subscription": active}
        )
        return Response({
            "has_active_subscription": active,
            "results": serializer.data,
        })


class AcademyContentDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, slug):
        content = get_object_or_404(AcademyContent, slug=slug, is_active=True, review_status=AcademyContent.ReviewStatus.APPROVED)
        if content.is_exclusive and not has_active_subscription(request.user):
            raise PermissionDenied("برای مشاهده این محتوای اختصاصی، اشتراک فعال لازم است.")
        return Response(AcademyContentDetailSerializer(content).data)


def get_accessible_academy_content(request, slug):
    content = get_object_or_404(
        AcademyContent,
        slug=slug,
        is_active=True,
        review_status=AcademyContent.ReviewStatus.APPROVED,
    )
    if content.is_exclusive and not has_active_subscription(request.user):
        raise PermissionDenied("برای مشاهده این محتوای اختصاصی، اشتراک فعال لازم است.")
    return content


class AcademyQuizView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, slug):
        content = get_accessible_academy_content(request, slug)
        questions = AcademyQuizQuestion.objects.filter(
            content=content, is_active=True
        ).order_by("position", "created_at")
        return Response({
            "content_slug": content.slug,
            "content_title": content.title,
            "total_questions": questions.count(),
            "questions": [{
                "id": str(question.id),
                "prompt": question.prompt,
                "options": [{"key": item["key"], "text": item["text"]} for item in question.options],
                "difficulty": question.difficulty,
                "position": question.position,
            } for question in questions],
        })

    def post(self, request, slug):
        content = get_accessible_academy_content(request, slug)
        submitted = request.data.get("answers")
        if not isinstance(submitted, list):
            return Response({"detail": "فهرست پاسخ‌ها معتبر نیست."}, status=400)

        question_ids = [str(item.get("question_id", "")) for item in submitted if isinstance(item, dict)]
        if len(question_ids) != len(submitted) or len(set(question_ids)) != len(question_ids):
            return Response({"detail": "شناسه سؤال تکراری یا نامعتبر است."}, status=400)
        try:
            for question_id in question_ids:
                uuid.UUID(question_id)
        except (ValueError, TypeError, AttributeError):
            return Response({"detail": "شناسه سؤال معتبر نیست."}, status=400)

        questions = list(AcademyQuizQuestion.objects.filter(
            content=content, is_active=True
        ).order_by("position", "created_at"))
        if not questions:
            return Response({"detail": "برای این درس هنوز آزمون فعالی ثبت نشده است."}, status=404)

        by_id = {str(question.id): question for question in questions}
        if not set(question_ids).issubset(by_id):
            return Response({"detail": "یک یا چند سؤال به این آزمون تعلق ندارند."}, status=400)

        selected_by_id = {}
        for item in submitted:
            selected = str(item.get("selected_option_key") or "").upper()
            question_id = str(item["question_id"])
            if selected and selected not in {"A", "B", "C", "D"}:
                return Response({"detail": "کلید گزینه انتخابی معتبر نیست."}, status=400)
            selected_by_id[question_id] = selected

        correct_count = 0
        with transaction.atomic():
            attempt = AcademyQuizAttempt.objects.create(
                user=request.user,
                content=content,
                total_questions=len(questions),
            )
            answer_rows = []
            for question in questions:
                selected = selected_by_id.get(str(question.id), "")
                correct = bool(selected and selected == question.correct_option_key)
                correct_count += int(correct)
                snapshot = {
                    "prompt": question.prompt,
                    "options": [{"key": item["key"], "text": item["text"]} for item in question.options],
                    "correct_option_key": question.correct_option_key,
                    "rationales": question.rationales,
                    "explanation": question.explanation,
                    "difficulty": question.difficulty,
                }
                answer_rows.append(AcademyQuizAnswer(
                    attempt=attempt,
                    question=question,
                    selected_option_key=selected,
                    is_correct=correct,
                    review_snapshot=snapshot,
                ))
            AcademyQuizAnswer.objects.bulk_create(answer_rows)
            attempt.correct_answers = correct_count
            attempt.completed_at = timezone.now()
            attempt.save(update_fields=["correct_answers", "completed_at"])

        return Response({
            "attempt_id": str(attempt.id),
            "total_questions": attempt.total_questions,
            "answered_questions": sum(bool(value) for value in selected_by_id.values()),
            "correct_answers": attempt.correct_answers,
            "percentage": attempt.percentage,
            "review_url": f"/api/v1/academy/quiz/attempts/{attempt.id}/",
            "league_score_added": 0,
        }, status=201)


class AcademyQuizAttemptDetailView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request, attempt_id):
        attempt = get_object_or_404(
            AcademyQuizAttempt.objects.prefetch_related("answers"),
            id=attempt_id,
            user=request.user,
        )
        return Response({
            "attempt_id": str(attempt.id),
            "content_title": attempt.content.title,
            "started_at": attempt.started_at,
            "completed_at": attempt.completed_at,
            "total_questions": attempt.total_questions,
            "correct_answers": attempt.correct_answers,
            "percentage": attempt.percentage,
            "league_score_added": 0,
            "answers": [{
                "question_id": str(answer.question_id),
                "prompt": answer.review_snapshot.get("prompt", ""),
                "options": answer.review_snapshot.get("options", []),
                "selected_option_key": answer.selected_option_key or None,
                "correct_option_key": answer.review_snapshot.get("correct_option_key"),
                "is_correct": answer.is_correct,
                "rationales": answer.review_snapshot.get("rationales", {}),
                "explanation": answer.review_snapshot.get("explanation", ""),
            } for answer in attempt.answers.all()],
        })


class AcademyQuizAttemptListView(APIView):
    """Private attempt history and evidence-based learning gaps for the signed-in user."""
    permission_classes = [IsAuthenticated]

    def get(self, request):
        from django.db.models import Count, Q

        try:
            limit = int(request.query_params.get("limit", 20))
        except (TypeError, ValueError):
            limit = 20
        limit = max(1, min(limit, 50))

        attempts = list(
            AcademyQuizAttempt.objects.filter(user=request.user)
            .select_related("content")
            .prefetch_related("answers")
            .order_by("-started_at")[:limit]
        )
        history = [{
            "attempt_id": str(attempt.id),
            "content_slug": attempt.content.slug,
            "content_title": attempt.content.title,
            "started_at": attempt.started_at,
            "completed_at": attempt.completed_at,
            "total_questions": attempt.total_questions,
            "correct_answers": attempt.correct_answers,
            "percentage": attempt.percentage,
            "league_score_added": 0,
        } for attempt in attempts]

        content_ids = {attempt.content_id for attempt in attempts}
        weakness = []
        if content_ids:
            rows = (
                AcademyQuizAnswer.objects.filter(
                    attempt__user=request.user,
                    attempt__content_id__in=content_ids,
                )
                .values("attempt__content__slug", "attempt__content__title",
                        "question_id", "review_snapshot")
                .annotate(
                    attempts=Count("id"),
                    wrong=Count("id", filter=Q(is_correct=False)),
                )
                .order_by("-wrong", "attempt__content__title")
            )
            for row in rows:
                wrong = row["wrong"]
                if not wrong:
                    continue
                snapshot = row["review_snapshot"] or {}
                weakness.append({
                    "content_slug": row["attempt__content__slug"],
                    "content_title": row["attempt__content__title"],
                    "question_id": str(row["question_id"]),
                    "prompt": snapshot.get("prompt", ""),
                    "attempts": row["attempts"],
                    "wrong_answers": wrong,
                    "error_rate": round(wrong * 100 / row["attempts"], 1),
                    "common_wrong_options": self._wrong_options(
                        request.user, row["question_id"], row["attempt__content__slug"]
                    ),
                    "league_score_added": 0,
                })

        return Response({
            "history": history,
            "learning_gaps": weakness[:30],
            "league_score_added": 0,
            "note": "این تحلیل فقط برای یادگیری است و هیچ امتیازی به رتبه رسمی لیگ اضافه نمی‌کند.",
        })

    @staticmethod
    def _wrong_options(user, question_id, content_slug):
        from collections import Counter

        keys = AcademyQuizAnswer.objects.filter(
            attempt__user=user,
            question_id=question_id,
            attempt__content__slug=content_slug,
            is_correct=False,
        ).exclude(selected_option_key="").values_list("selected_option_key", flat=True)
        return [{"option_key": key, "count": count} for key, count in Counter(keys).most_common(4)]

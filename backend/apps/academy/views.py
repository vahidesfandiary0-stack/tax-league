from django.db.models import Prefetch
from django.shortcuts import get_object_or_404
from django.utils import timezone
from rest_framework.exceptions import PermissionDenied
from rest_framework.generics import ListAPIView
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.subscriptions.models import UserSubscription
from .models import AcademyContent, Course, Lesson, Section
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

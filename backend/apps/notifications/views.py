from django.db import models
from django.db.models import Case, IntegerField, Q, When, Value
from django.utils import timezone
from rest_framework import generics
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.exams.models import Exam
from .models import Notification, ShowcaseSlide
from .serializers import NotificationSerializer


class NotificationListView(generics.ListAPIView):
    permission_classes = [IsAuthenticated]
    serializer_class = NotificationSerializer

    def get_queryset(self):
        return Notification.objects.filter(recipient=self.request.user)[:100]


class NotificationMarkReadView(APIView):
    permission_classes = [IsAuthenticated]

    def post(self, request, notification_id):
        updated = Notification.objects.filter(
            pk=notification_id, recipient=request.user, read_at__isnull=True
        ).update(read_at=timezone.now())
        if not updated:
            exists = Notification.objects.filter(pk=notification_id, recipient=request.user).exists()
            if not exists:
                from rest_framework.exceptions import NotFound
                raise NotFound("اعلان پیدا نشد.")
        notification = Notification.objects.get(pk=notification_id, recipient=request.user)
        return Response(NotificationSerializer(notification).data)


class ShowcaseSlideListView(APIView):
    permission_classes = [IsAuthenticated]

    def get(self, request):
        now = timezone.now()
        slides = list(
            ShowcaseSlide.objects.filter(is_active=True)
            .filter(
                Q(starts_at__isnull=True) | Q(starts_at__lte=now),
                Q(ends_at__isnull=True) | Q(ends_at__gt=now),
            )
            .order_by(
                Case(
                    When(kind=ShowcaseSlide.Kind.FOUNDER, then=Value(0)),
                    When(kind=ShowcaseSlide.Kind.LOGO, then=Value(1)),
                    When(kind=ShowcaseSlide.Kind.EXAM_COUNTDOWN, then=Value(2)),
                    default=Value(3),
                    output_field=IntegerField(),
                ),
                "sort_order",
                "pk",
            )
        )

        # A countdown is shown only while a published, free official night exam
        # is scheduled for the future or is currently running.
        next_exam = (
            Exam.objects.filter(
                kind=Exam.Kind.NIGHT,
                status=Exam.Status.PUBLISHED,
                counts_for_league=True,
                requires_purchase=False,
                price_irr=0,
                starts_at__isnull=False,
                ends_at__gt=now,
            )
            .filter(starts_at__lt=models.F("ends_at"))
            .order_by("starts_at", "created_at")
            .first()
        )
        result = []
        for slide in slides:
            if slide.kind == "exam_countdown":
                if next_exam is None:
                    continue
                is_running = next_exam.starts_at <= now < next_exam.ends_at
                target_at = next_exam.ends_at if is_running else next_exam.starts_at
            else:
                is_running = False
                target_at = None

            result.append({
                "id": slide.pk,
                "kind": slide.kind,
                "title": slide.title,
                "body": slide.body,
                "image_url": (
                    request.build_absolute_uri(slide.image.url)
                    if slide.image
                    else slide.image_url
                ),
                "duration_seconds": slide.duration_seconds,
                "sort_order": slide.sort_order,
                "starts_at": slide.starts_at,
                "ends_at": slide.ends_at,
                **({
                    "target_at": target_at,
                    "countdown_phase": "ending" if is_running else "starting",
                    "exam_title": next_exam.title,
                    "exam_starts_at": next_exam.starts_at,
                    "exam_ends_at": next_exam.ends_at,
                    "server_now": now,
                } if slide.kind == "exam_countdown" else {}),
            })
        return Response(result)

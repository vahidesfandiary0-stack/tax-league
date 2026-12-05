from rest_framework import serializers

from .models import AcademyContent, AcademySource, Course, Lesson, Section


class LessonSerializer(serializers.ModelSerializer):
    class Meta:
        model = Lesson
        fields = (
            "id", "title", "summary", "content", "video_url",
            "duration_minutes", "position",
        )


class SectionSerializer(serializers.ModelSerializer):
    class Meta:
        model = Section
        fields = ("id", "title", "description", "access_level", "position")


class CourseSerializer(serializers.ModelSerializer):
    sections = SectionSerializer(many=True, read_only=True)

    class Meta:
        model = Course
        fields = ("id", "title", "slug", "description", "cover_image_url", "sections")


class AcademyContentListSerializer(serializers.ModelSerializer):
    is_locked = serializers.SerializerMethodField()
    source_title = serializers.SerializerMethodField()
    publication_status = serializers.SerializerMethodField()

    class Meta:
        model = AcademyContent
        fields = [
            "id", "slug", "title", "summary", "category", "is_exclusive",
            "is_locked", "source_title", "legal_effective_date", "publication_status",
        ]

    def get_publication_status(self, obj):
        if obj.is_active and obj.review_status == AcademyContent.ReviewStatus.APPROVED:
            return "available"
        if obj.review_status == AcademyContent.ReviewStatus.IN_REVIEW:
            return "in_review"
        return "preparing"

    def get_is_locked(self, obj):
        approved_and_active = (
            obj.is_active
            and obj.review_status == AcademyContent.ReviewStatus.APPROVED
        )
        return bool(
            not approved_and_active
            or (obj.is_exclusive and not self.context.get("has_subscription", False))
        )

    def get_source_title(self, obj):
        approved_and_active = (
            obj.is_active
            and obj.review_status == AcademyContent.ReviewStatus.APPROVED
        )
        if not approved_and_active:
            return None
        if obj.is_exclusive and not self.context.get("has_subscription", False):
            return None
        return obj.source_title


class AcademySourceSerializer(serializers.ModelSerializer):
    class Meta:
        model = AcademySource
        fields = (
            "source_type", "title", "citation", "url", "published_on",
            "effective_from", "effective_until", "is_primary",
        )


class AcademyContentDetailSerializer(serializers.ModelSerializer):
    sources = AcademySourceSerializer(many=True, read_only=True)


    class Meta:
        model = AcademyContent
        fields = [
            "id", "slug", "title", "summary", "category", "body",
            "source_title", "source_url", "legal_effective_date", "trap_type",
            "learning_objectives", "confidence", "sources", "updated_at",
        ]

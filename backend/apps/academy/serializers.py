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

    class Meta:
        model = AcademyContent
        fields = [
            "id", "slug", "title", "summary", "category", "is_exclusive",
            "is_locked", "source_title", "legal_effective_date",
        ]

    def get_is_locked(self, obj):
        return bool(obj.is_exclusive and not self.context.get("has_subscription", False))

    def get_source_title(self, obj):
        if obj.is_exclusive and not self.context.get("has_subscription", False):
            return None
        return obj.source_title


class AcademySourceSerializer(serializers.ModelSerializer):
    class Meta:
        model = AcademySource
        fields = (
            "source_type", "title", "citation", "url", "published_on",
            "effective_from", "effective_until", "is_primary", "notes",
        )


class AcademyContentDetailSerializer(serializers.ModelSerializer):
    sources = AcademySourceSerializer(many=True, read_only=True)


    class Meta:
        model = AcademyContent
        fields = [
            "id", "slug", "title", "summary", "category", "body",
            "source_title", "source_url", "legal_effective_date", "trap_type",\n            "learning_objectives", "confidence", "sources", "updated_at",
        ]

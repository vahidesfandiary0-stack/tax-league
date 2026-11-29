from django.urls import path

from .views import (
    AcademyContentDetailView,
    AcademyContentListView,
    CourseDetailView,
    CourseListView,
    LessonDetailView,
    SectionLessonsView,
)

urlpatterns = [
    path("courses/", CourseListView.as_view(), name="academy-courses"),
    path("courses/<slug:slug>/", CourseDetailView.as_view(), name="academy-course-detail"),
    path("sections/<uuid:section_id>/lessons/", SectionLessonsView.as_view(), name="academy-section-lessons"),
    path("lessons/<uuid:lesson_id>/", LessonDetailView.as_view(), name="academy-lesson-detail"),
    path("content/", AcademyContentListView.as_view(), name="academy-content-list"),
    path("content/<slug:slug>/", AcademyContentDetailView.as_view(), name="academy-content-detail"),
]

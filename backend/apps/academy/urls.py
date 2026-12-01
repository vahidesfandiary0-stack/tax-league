from django.urls import path

from .views import (
    AcademyContentDetailView,
    AcademyContentListView,
    AcademyQuizAttemptDetailView,\n    AcademyQuizAttemptListView,
    AcademyQuizView,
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
    path("content/<slug:slug>/quiz/", AcademyQuizView.as_view(), name="academy-quiz"),
    path("quiz/attempts/", AcademyQuizAttemptListView.as_view(), name="academy-quiz-attempt-list"),\n    path("quiz/attempts/<uuid:attempt_id>/", AcademyQuizAttemptDetailView.as_view(), name="academy-quiz-attempt-detail"),
]

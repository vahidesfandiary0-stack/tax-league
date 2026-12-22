from django.urls import path

from .views import (
    PublishedQuestionDetailView, PublishedQuestionListView, GameQuestionListView, GameQuestionAnswerView,
    DesignerQuestionListCreateView, DesignerQuestionDetailView,
    DesignerQuestionSubmitView, DesignerQuestionRevisionListView,
)

urlpatterns = [
    path("designer/", DesignerQuestionListCreateView.as_view(), name="designer-question-list-create"),
    path("designer/<uuid:question_id>/", DesignerQuestionDetailView.as_view(), name="designer-question-detail"),
    path("designer/<uuid:question_id>/submit/", DesignerQuestionSubmitView.as_view(), name="designer-question-submit"),
    path("designer/<uuid:question_id>/revisions/", DesignerQuestionRevisionListView.as_view(), name="designer-question-revisions"),
    path("games/quiz/", GameQuestionListView.as_view(), name="game-question-list"),
    path("games/quiz/<uuid:question_id>/answer/", GameQuestionAnswerView.as_view(), name="game-question-answer"),
    path("", PublishedQuestionListView.as_view(), name="published-question-list"),
    path("<uuid:pk>/", PublishedQuestionDetailView.as_view(), name="published-question-detail"),
]

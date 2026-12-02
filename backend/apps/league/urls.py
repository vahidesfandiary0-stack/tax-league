from django.urls import path

from .views import ActiveSeasonView, LatestNightExamLeaderboardView, LeaderboardView, MyLeagueStatsView, ProvincialLeaderboardView, CityLeaderboardView, LeagueAppealListCreateView, LeagueAppealReviewView, MyTopRecordsView

urlpatterns = [
    path("season/", ActiveSeasonView.as_view(), name="league-active-season"),
    path("leaderboard/", LeaderboardView.as_view(), name="league-leaderboard"),
    path("night/latest-leaderboard/", LatestNightExamLeaderboardView.as_view(), name="league-latest-night-leaderboard"),
    path("provincial-leaderboard/", ProvincialLeaderboardView.as_view(), name="league-provincial-leaderboard"),
    path("city-leaderboard/", CityLeaderboardView.as_view(), name="league-city-leaderboard"),
    path("me/", MyLeagueStatsView.as_view(), name="league-my-stats") ,
    path("me/top-records/", MyTopRecordsView.as_view(), name="league-my-top-records"),
    path("appeals/", LeagueAppealListCreateView.as_view(), name="league-appeals"),
    path("appeals/<uuid:appeal_id>/review/", LeagueAppealReviewView.as_view(), name="league-appeal-review"),
]

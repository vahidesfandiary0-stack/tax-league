from django.urls import path

from .views import (RequestOTPView, VerifyOTPView, ProfileLocationView, LocationsView, ProfileNameView, TaxAuditProgressView)

urlpatterns = [
    path("auth/locations/", LocationsView.as_view(), name="locations"),
    path("auth/request-otp/", RequestOTPView.as_view(), name="request-otp"),
    path("auth/verify-otp/", VerifyOTPView.as_view(), name="verify-otp"),
    path("auth/profile/location/", ProfileLocationView.as_view(), name="profile-location"),
    path("auth/profile/name/", ProfileNameView.as_view(), name="profile-name"),
    path("auth/games/tax-audit-progress/", TaxAuditProgressView.as_view(), name="tax-audit-progress"),
]

from django.urls import path

from .views import RequestOTPView, VerifyOTPView, CompleteProfileView

urlpatterns = [
    path("auth/request-otp/", RequestOTPView.as_view(), name="request-otp"),
    path("auth/verify-otp/", VerifyOTPView.as_view(), name="verify-otp"),
    path("auth/profile/", CompleteProfileView.as_view(), name="auth-profile"),
]

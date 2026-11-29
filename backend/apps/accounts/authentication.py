from rest_framework.authentication import SessionAuthentication, TokenAuthentication
from rest_framework.exceptions import AuthenticationFailed


PROFILE_COMPLETION_PATH = "/api/v1/auth/profile/"


def _enforce_full_name(request, user):
    if (
        user is not None
        and user.is_authenticated
        and not getattr(user, "has_full_name", False)
        and request.path != PROFILE_COMPLETION_PATH
    ):
        raise AuthenticationFailed(
            "برای ادامه استفاده از لیگ، ابتدا نام و نام خانوادگی خود را تکمیل کنید.",
            code="profile_incomplete",
        )


class ProfileRequiredTokenAuthentication(TokenAuthentication):
    def authenticate(self, request):
        result = super().authenticate(request)
        if result is not None:
            _enforce_full_name(request, result[0])
        return result


class ProfileRequiredSessionAuthentication(SessionAuthentication):
    def authenticate(self, request):
        result = super().authenticate(request)
        if result is not None:
            _enforce_full_name(request, result[0])
        return result

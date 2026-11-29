import re
from rest_framework import serializers


class RequestOTPSerializer(serializers.Serializer):
    phone_number = serializers.CharField(max_length=20)

    def validate_phone_number(self, value):
        normalized = re.sub(r"[\s()-]", "", value)
        if not re.fullmatch(r"\+?[0-9]{8,15}", normalized):
            raise serializers.ValidationError("شماره تلفن معتبر نیست.")
        return normalized


class VerifyOTPSerializer(serializers.Serializer):
    phone_number = serializers.CharField(max_length=20)
    code = serializers.RegexField(r"^[0-9]{6}$")


class CompleteProfileSerializer(serializers.Serializer):
    first_name = serializers.CharField(max_length=80, trim_whitespace=True)
    last_name = serializers.CharField(max_length=80, trim_whitespace=True)

    def validate_first_name(self, value):
        if not value:
            raise serializers.ValidationError("واردکردن نام الزامی است.")
        return value

    def validate_last_name(self, value):
        if not value:
            raise serializers.ValidationError("واردکردن نام خانوادگی الزامی است.")
        return value

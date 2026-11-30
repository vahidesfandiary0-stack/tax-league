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
    province = serializers.CharField(max_length=32, required=False, allow_blank=False)
    city = serializers.CharField(max_length=64, required=False, allow_blank=False)


class ProfileLocationSerializer(serializers.Serializer):
    province = serializers.CharField(max_length=32)
    city = serializers.CharField(max_length=64, allow_blank=True, required=False, default="")

    def validate_province(self, value):
        value = value.strip()
        if not value:
            raise serializers.ValidationError("انتخاب استان الزامی است.")
        return value

    def validate_city(self, value):
        return value.strip()

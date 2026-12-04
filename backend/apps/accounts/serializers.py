import re
from rest_framework import serializers
from .locations import is_valid_location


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

    def validate(self, attrs):
        has_province = "province" in attrs
        has_city = "city" in attrs
        if has_province != has_city:
            raise serializers.ValidationError(
                "استان و شهر باید هم‌زمان انتخاب شوند."
            )
        if has_province:
            province = attrs["province"].strip()
            city = attrs["city"].strip()
            if not is_valid_location(province, city):
                raise serializers.ValidationError({
                    "city": "شهر انتخاب‌شده در فهرست استان انتخابی معتبر نیست."
                })
            attrs["province"] = province
            attrs["city"] = city
        return attrs


class DisplayNameSerializer(serializers.Serializer):
    display_name = serializers.CharField(max_length=80, trim_whitespace=True)

    def validate_display_name(self, value):
        value = " ".join(value.split())
        if len(value) < 3 or len(value.split()) < 2:
            raise serializers.ValidationError(
                "نام و نام خانوادگی را کامل وارد کنید."
            )
        return value


class ProfileLocationSerializer(serializers.Serializer):
    province = serializers.CharField(max_length=32, required=False)
    city = serializers.CharField(max_length=64, allow_blank=True, required=False)

    def validate(self, attrs):
        if not attrs:
            raise serializers.ValidationError("حداقل یکی از فیلدهای استان یا شهر باید ارسال شود.")
        user = self.context["request"].user
        if "city" in attrs and "province" not in attrs and not user.province:
            raise serializers.ValidationError({"province": "برای ثبت شهر، ابتدا باید استان را انتخاب کنید."})
        return attrs

    def validate_province(self, value):
        value = value.strip()
        if not value:
            raise serializers.ValidationError("انتخاب استان الزامی است.")
        return value

    def validate_city(self, value):
        return value.strip()

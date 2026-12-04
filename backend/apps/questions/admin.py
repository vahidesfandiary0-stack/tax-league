from django import forms
from django.conf import settings
from django.contrib import admin, messages
import json
import unicodedata

from django.core.exceptions import ValidationError

from config.admin_audit import record_admin_action
from apps.exams.focus import get_exam_focus_state

from .models import Question, QuestionOption
from .services import publish_question, review_question, submit_for_review




def is_premium_content_owner(user):
    """Only explicitly allowlisted superusers may edit or approve premium analysis."""
    return bool(
        user
        and user.is_authenticated
        and user.is_active
        and user.is_staff
        and user.is_superuser
        and user.pk in getattr(settings, "QUESTION_PREMIUM_OWNER_IDS", ())
    )


PREMIUM_CONTENT_FIELDS = (
    "trap_analysis",
    "solving_technique",
    "option_analysis",
    "golden_points",
    "fast_solution",
    "similar_exercise",
    "learning_summary",
)


def premium_option_analysis_issue(question, content):
    """Return a review warning unless every real option has one exact analysis."""
    options = list(question.options.values_list("text", "is_correct"))
    notes = content.get("option_analyses", []) if isinstance(content, dict) else []
    if not question.explanation.strip():
        return "توضیح عمومی پاسخ باید پیش از آماده‌سازی محتوای اختصاصی تکمیل شود."
    if not question.source_reference.strip():
        return "مستند یا منبع قانونی سؤال باید پیش از آماده‌سازی محتوای اختصاصی ثبت شود."
    if len(options) != 4:
        return "برای آماده‌سازی تحلیل اختصاصی، سؤال باید دقیقاً چهار گزینه داشته باشد."
    if sum(1 for _, is_correct in options if is_correct) != 1:
        return "سؤال باید دقیقاً یک گزینه صحیح داشته باشد."
    if not isinstance(notes, list) or len(notes) != 4:
        return "برای آماده‌سازی تحلیل اختصاصی، تحلیل جداگانه هر چهار گزینه الزامی است."

    def normalize(value):
        return unicodedata.normalize("NFC", str(value or "")).strip()

    expected = [normalize(option_text) for option_text, _ in options]
    if any(not value for value in expected) or len(set(expected)) != 4:
        return "متن چهار گزینه باید غیرخالی و یکتا باشد."
    supplied = {}
    for row in notes:
        if not isinstance(row, dict):
            return "ساختار تحلیل گزینه‌ها معتبر نیست."
        option_text = normalize(row.get("option_text"))
        analysis = normalize(row.get("analysis"))
        if not option_text or not analysis:
            return "متن گزینه و تحلیل هر چهار ردیف باید تکمیل شود."
        if option_text in supplied:
            return "برای یک گزینه بیش از یک تحلیل ثبت شده است."
        supplied[option_text] = analysis
    if set(supplied) != set(expected):
        return "متن گزینه‌های تحلیل‌شده باید دقیقاً با چهار گزینه واقعی سؤال مطابقت داشته باشد."
    return None


class QuestionAdminForm(forms.ModelForm):
    trap_analysis = forms.CharField(label="تحلیل تله‌های سؤال", required=False, widget=forms.Textarea)
    solving_technique = forms.CharField(label="تکنیک حل", required=False, widget=forms.Textarea)
    option_analysis = forms.CharField(label="تحلیل اختصاصی گزینه‌ها", required=False, widget=forms.Textarea)
    golden_points = forms.CharField(label="نکات طلایی", required=False, widget=forms.Textarea)
    fast_solution = forms.CharField(label="روش حل سریع", required=False, widget=forms.Textarea)
    similar_exercise = forms.CharField(label="تمرین مشابه", required=False, widget=forms.Textarea)
    learning_summary = forms.CharField(label="جمع‌بندی آموزشی", required=False, widget=forms.Textarea)
    option_analyses_json = forms.CharField(
        label="تحلیل جداگانه هر گزینه (JSON)",
        required=False,
        help_text='قالب: [{"option_text":"متن گزینه","analysis":"علت درستی یا انحراف گزینه"}]',
        widget=forms.Textarea,
    )
    premium_is_ready = forms.BooleanField(label="محتوای اختصاصی پس از بازبینی آماده نمایش است", required=False)

    class Meta:
        model = Question
        exclude = ("premium_analysis",)

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        content = self.instance.premium_analysis if self.instance and isinstance(self.instance.premium_analysis, dict) else {}
        for field in PREMIUM_CONTENT_FIELDS:
            self.fields[field].initial = content.get(field, "")
            self.fields[field].help_text = (
                "در سؤال متغیر، از همان نام‌گذاری متغیرهای صورت سؤال و گزینه‌ها "
                "استفاده کنید؛ نمونه: {amount}. مقدار در نسخه هر داوطلب جای‌گذاری می‌شود."
            )
        self.fields["option_analyses_json"].help_text = (
            'در سؤال متغیر، متن option_text و analysis نیز از قالب‌هایی مانند {amount} پشتیبانی می‌کنند؛ '
            'متن option_text باید پس از جای‌گذاری دقیقاً با متن گزینه متناظر شود.'
        )
        self.fields["option_analyses_json"].initial = json.dumps(
            content.get("option_analyses", []), ensure_ascii=False, indent=2
        )
        self.fields["premium_is_ready"].initial = bool(content.get("is_ready"))

    def clean(self):
        cleaned = super().clean()
        raw_option_analyses = (cleaned.get("option_analyses_json") or "").strip()
        try:
            option_analyses = json.loads(raw_option_analyses) if raw_option_analyses else []
        except (TypeError, ValueError):
            self.add_error("option_analyses_json", "ساختار باید JSON معتبر باشد.")
            option_analyses = []
        if not isinstance(option_analyses, list) or len(option_analyses) > 4:
            self.add_error("option_analyses_json", "حداکثر چهار تحلیل گزینه در قالب فهرست JSON مجاز است.")
            option_analyses = []
        seen_option_texts = set()
        for index, row in enumerate(option_analyses):
            if not isinstance(row, dict):
                self.add_error("option_analyses_json", f"ردیف {index + 1} باید یک شیء JSON باشد.")
                continue
            option_text = str(row.get("option_text") or "").strip()
            analysis = str(row.get("analysis") or "").strip()
            if not option_text or not analysis:
                self.add_error("option_analyses_json", f"متن گزینه و تحلیل ردیف {index + 1} الزامی است.")
            if option_text in seen_option_texts:
                self.add_error("option_analyses_json", "برای هر متن گزینه فقط یک تحلیل ثبت کنید.")
            seen_option_texts.add(option_text)
            row["option_text"] = option_text
            row["analysis"] = analysis
        cleaned["premium_option_analyses"] = option_analyses
        if cleaned.get("premium_is_ready") and not self.fields["premium_is_ready"].disabled:
            missing = [field for field in PREMIUM_CONTENT_FIELDS if not str(cleaned.get(field) or "").strip()]
            if missing:
                raise forms.ValidationError("برای آماده‌سازی محتوای اختصاصی، هر هفت بخش باید تکمیل شوند.")
        return cleaned

    def save(self, commit=True):
        question = super().save(commit=False)
        content = dict(question.premium_analysis or {}) if isinstance(question.premium_analysis, dict) else {}
        for field in PREMIUM_CONTENT_FIELDS:
            content[field] = (self.cleaned_data.get(field) or "").strip()
        # Preserve compatibility with older mobile clients while exposing the
        # complete structured fields to newer analysis-lab screens.
        content["trap"] = content["trap_analysis"]
        content["learning"] = content["learning_summary"]
        content["study_recommendation"] = content["golden_points"]
        content["option_analyses"] = self.cleaned_data.get("premium_option_analyses", [])
        content["is_ready"] = bool(self.cleaned_data.get("premium_is_ready"))
        question.premium_analysis = content
        if commit:
            question.save()
            self.save_m2m()
        return question


def warn_admin_during_exam(request):
    if get_exam_focus_state()["active"]:
        messages.warning(
            request,
            "حالت تمرکز آزمون فعال است؛ دسترسی مدیریتی شما محفوظ است. سؤال‌های منتشرشده "
            "به‌دلیل حفظ نسخهٔ پاسخ‌های آزمون قابل ویرایش مستقیم نیستند؛ برای اصلاح، نسخهٔ جدید بسازید.",
        )


class QuestionOptionInline(admin.TabularInline):
    model = QuestionOption
    extra = 4
    max_num = 4


@admin.action(description="ارسال سؤالات انتخاب‌شده برای بررسی (توسط نویسنده)")
def submit_selected(modeladmin, request, queryset):
    count = 0
    changed = []
    for question in queryset:
        try:
            submit_for_review(question.pk, request.user)
            changed.append(question)
            count += 1
        except (ValidationError, Question.DoesNotExist) as exc:
            modeladmin.message_user(request, f"{question.pk}: {exc}", level=messages.ERROR)
    record_admin_action(request.user, changed, "ارسال سؤال برای بازبینی")
    modeladmin.message_user(request, f"{count} سؤال ارسال شد.")


@admin.action(description="تأیید سؤالات انتخاب‌شده (بازبین غیرنویسنده)")
def approve_selected(modeladmin, request, queryset):
    count = 0
    changed = []
    for question in queryset:
        try:
            review_question(question.pk, request.user, True, "تأیید از پنل مدیریت")
            changed.append(question)
            count += 1
        except (ValidationError, Question.DoesNotExist) as exc:
            modeladmin.message_user(request, f"{question.pk}: {exc}", level=messages.ERROR)
    record_admin_action(request.user, changed, "تأیید سؤال توسط بازبین")
    modeladmin.message_user(request, f"{count} سؤال تأیید شد.")


@admin.action(description="رد سؤالات انتخاب‌شده")
def reject_selected(modeladmin, request, queryset):
    count = 0
    changed = []
    for question in queryset:
        try:
            review_question(question.pk, request.user, False, "رد از پنل مدیریت")
            changed.append(question)
            count += 1
        except (ValidationError, Question.DoesNotExist) as exc:
            modeladmin.message_user(request, f"{question.pk}: {exc}", level=messages.ERROR)
    record_admin_action(request.user, changed, "رد سؤال توسط بازبین")
    modeladmin.message_user(request, f"{count} سؤال رد شد.")


@admin.action(description="انتشار سؤالات تأییدشده")
def publish_selected(modeladmin, request, queryset):
    if not request.user.is_superuser:
        modeladmin.message_user(request, "انتشار نهایی فقط با تأیید مالک سامانه مجاز است.", level=messages.ERROR)
        return
    count = 0
    published = []
    for question in queryset:
        try:
            publish_question(question.pk, request.user)
            published.append(question)
            count += 1
        except (ValidationError, Question.DoesNotExist) as exc:
            modeladmin.message_user(request, f"{question.pk}: {exc}", level=messages.ERROR)
    record_admin_action(request.user, published, "انتشار سؤال تأییدشده")
    modeladmin.message_user(request, f"{count} سؤال منتشر شد.")


@admin.register(Question)
class QuestionAdmin(admin.ModelAdmin):
    form = QuestionAdminForm
    list_display = ("id", "subject", "difficulty", "provenance", "status", "author", "reviewer", "version", "created_at")
    list_filter = ("subject", "difficulty", "provenance", "status")
    search_fields = ("prompt", "source_reference", "author__phone_number")
    readonly_fields = ("reviewer", "review_decision", "review_reason", "reviewed_at", "published_at", "created_at", "updated_at")
    inlines = [QuestionOptionInline]
    actions = [submit_selected, approve_selected, reject_selected, publish_selected]

    def get_form(self, request, obj=None, change=False, **kwargs):
        form = super().get_form(request, obj, change=change, **kwargs)
        if is_premium_content_owner(request.user):
            return form

        class RestrictedPremiumForm(form):
            def __init__(self, *args, **form_kwargs):
                super().__init__(*args, **form_kwargs)
                for field in PREMIUM_CONTENT_FIELDS + ("option_analyses_json", "premium_is_ready"):
                    self.fields[field].disabled = True

        return RestrictedPremiumForm

    def get_readonly_fields(self, request, obj=None):
        fields = list(super().get_readonly_fields(request, obj))
        if obj and obj.status == Question.Status.PUBLISHED:
            fields.extend([
                "subject", "difficulty", "prompt", "variant_config", "explanation",
                "source_reference", "valid_from", "valid_until", "provenance",
                "provenance_note", "status", "version", "author",
            ])
        return tuple(dict.fromkeys(fields))

    def save_model(self, request, obj, form, change):
        content = dict(obj.premium_analysis or {})
        if is_premium_content_owner(request.user) and content.get("is_ready"):
            missing = [field for field in PREMIUM_CONTENT_FIELDS if not str(content.get(field) or "").strip()]
            if missing:
                content["is_ready"] = False
                self.message_user(
                    request,
                    "تأیید محتوای اختصاصی انجام نشد؛ هر هفت بخش باید تکمیل شوند.",
                    level=messages.ERROR,
                )
        obj.premium_analysis = content
        if change and obj.status == Question.Status.PUBLISHED:
            # Keep the published question immutable while allowing owner-only
            # updates to its separate premium learning payload.
            Question.objects.filter(pk=obj.pk).update(premium_analysis=content)
        else:
            super().save_model(request, obj, form, change)

    def save_related(self, request, form, formsets, change):
        super().save_related(request, form, formsets, change)
        if not is_premium_content_owner(request.user):
            return
        content = form.instance.premium_analysis
        if not isinstance(content, dict) or not content.get("is_ready"):
            return
        issue = premium_option_analysis_issue(form.instance, content)
        if issue:
            content["is_ready"] = False
            Question.objects.filter(pk=form.instance.pk).update(premium_analysis=content)
            form.instance.premium_analysis = content
            self.message_user(
                request,
                f"محتوای اختصاصی آماده نمایش نشد: {issue}",
                level=messages.WARNING,
            )

    def changelist_view(self, request, extra_context=None):
        warn_admin_during_exam(request)
        return super().changelist_view(request, extra_context)

    def changeform_view(self, request, object_id=None, form_url="", extra_context=None):
        warn_admin_during_exam(request)
        return super().changeform_view(request, object_id, form_url, extra_context)

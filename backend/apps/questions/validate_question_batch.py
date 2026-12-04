from datetime import date

from django.core.exceptions import ValidationError

from .models import Question


DIFFICULTY_ALIASES = {
    "specialized": Question.Difficulty.SPECIALIST,
    "specialist": Question.Difficulty.SPECIALIST,
}


def _nonempty(value, field, max_length=None):
    if not isinstance(value, str) or not value.strip():
        raise ValidationError({field: "این مقدار الزامی است و نباید خالی باشد."})
    value = value.strip()
    if max_length and len(value) > max_length:
        raise ValidationError({field: f"حداکثر طول مجاز {max_length} نویسه است."})
    return value


def _date(value, field):
    if value in (None, ""):
        return None
    if isinstance(value, date):
        return value
    try:
        return date.fromisoformat(str(value))
    except (TypeError, ValueError):
        raise ValidationError({field: "تاریخ باید با قالب YYYY-MM-DD باشد."})


def validate_question_batch(payload, existing_prompts=None):
    """Validate a canonical JSON batch and return normalized draft-ready records.

    Accepted top-level forms are a list of question objects or
    {"schema_version": 1, "questions": [...]}.
    Imported records are always created as DRAFT; this validator never publishes.
    """
    if isinstance(payload, dict):
        if payload.get("schema_version", 1) != 1:
            raise ValidationError("نسخه ساختار بسته سؤال پشتیبانی نمی‌شود.")
        records = payload.get("questions")
    else:
        records = payload

    if not isinstance(records, list) or not records:
        raise ValidationError("بسته باید شامل آرایه غیرخالی questions باشد.")

    known_subjects = set(Question.Subject.values)
    known_difficulties = set(Question.Difficulty.values)
    known_provenance = set(Question.Provenance.values)
    seen_prompts = {str(item).strip().casefold() for item in (existing_prompts or [])}
    normalized = []

    for index, raw in enumerate(records, start=1):
        prefix = f"سؤال شماره {index}"
        if not isinstance(raw, dict):
            raise ValidationError(f"{prefix}: هر سؤال باید یک شیء JSON باشد.")

        subject = raw.get("subject")
        if subject not in known_subjects:
            raise ValidationError(f"{prefix}: subject نامعتبر است.")

        difficulty = str(raw.get("difficulty", Question.Difficulty.MEDIUM))
        difficulty = DIFFICULTY_ALIASES.get(difficulty, difficulty)
        if difficulty not in known_difficulties:
            raise ValidationError(f"{prefix}: difficulty نامعتبر است.")

        prompt = _nonempty(raw.get("prompt"), f"{prefix}.prompt")
        prompt_key = prompt.casefold()
        if prompt_key in seen_prompts:
            raise ValidationError(f"{prefix}: متن سؤال تکراری است.")
        seen_prompts.add(prompt_key)

        explanation = _nonempty(raw.get("explanation"), f"{prefix}.explanation")
        source_reference = _nonempty(raw.get("source_reference"), f"{prefix}.source_reference", 500)

        options = raw.get("options")
        if not isinstance(options, list) or len(options) != 4:
            raise ValidationError(f"{prefix}: دقیقاً چهار گزینه لازم است.")
        normalized_options = []
        positions = set()
        correct_count = 0
        for option_index, option in enumerate(options, start=1):
            if not isinstance(option, dict):
                raise ValidationError(f"{prefix}: هر گزینه باید شیء JSON باشد.")
            position = option.get("position", option_index)
            if isinstance(position, bool) or not isinstance(position, int) or position not in (1, 2, 3, 4):
                raise ValidationError(f"{prefix}: شماره گزینه باید بین ۱ تا ۴ باشد.")
            if position in positions:
                raise ValidationError(f"{prefix}: شماره گزینه تکراری است.")
            positions.add(position)
            text = _nonempty(option.get("text"), f"{prefix}.options[{option_index}].text")
            is_correct = option.get("is_correct", False)
            if not isinstance(is_correct, bool):
                raise ValidationError(f"{prefix}: is_correct باید true یا false باشد.")
            correct_count += int(is_correct)
            normalized_options.append({
                "position": position,
                "text": text,
                "is_correct": is_correct,
            })
        if positions != {1, 2, 3, 4} or correct_count != 1:
            raise ValidationError(f"{prefix}: چهار شماره یکتا و دقیقاً یک پاسخ صحیح لازم است.")

        provenance = raw.get("provenance", Question.Provenance.RECONSTRUCTED)
        if provenance not in known_provenance:
            raise ValidationError(f"{prefix}: provenance نامعتبر است.")

        valid_from = _date(raw.get("valid_from"), f"{prefix}.valid_from")
        valid_until = _date(raw.get("valid_until"), f"{prefix}.valid_until")
        if valid_from and valid_until and valid_until < valid_from:
            raise ValidationError(f"{prefix}: پایان اعتبار قبل از شروع اعتبار است.")

        premium_analysis = raw.get("premium_analysis", {})
        if premium_analysis is None:
            premium_analysis = {}
        if not isinstance(premium_analysis, dict):
            raise ValidationError(f"{prefix}: premium_analysis باید شیء باشد.")
        option_analyses = premium_analysis.get("option_analyses", [])
        if option_analyses and (
            not isinstance(option_analyses, list)
            or len(option_analyses) != 4
            or any(
                not isinstance(item, dict)
                or not str(item.get("option_text", "")).strip()
                or not str(item.get("analysis", "")).strip()
                for item in option_analyses
            )
        ):
            raise ValidationError(f"{prefix}: تحلیل اختصاصی باید برای هر چهار گزینه کامل باشد.")

        normalized.append({
            "subject": subject,
            "difficulty": difficulty,
            "prompt": prompt,
            "explanation": explanation,
            "source_reference": source_reference,
            "provenance": provenance,
            "provenance_note": str(raw.get("provenance_note", "")).strip()[:500],
            "valid_from": valid_from,
            "valid_until": valid_until,
            "premium_analysis": premium_analysis,
            "options": normalized_options,
        })

    return normalized

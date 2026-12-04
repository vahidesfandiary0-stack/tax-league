import json

import pytest
from django.core.exceptions import ValidationError
from django.core.management import call_command, CommandError

from apps.accounts.models import User
from apps.questions.models import Question, QuestionOption, QuestionRevision
from apps.questions.validate_question_batch import validate_question_batch


def sample_question(prompt="سؤال نمونه برای واردسازی"):
    return {
        "subject": "direct_tax",
        "difficulty": "specialized",
        "prompt": prompt,
        "explanation": "توضیح مستند پاسخ",
        "source_reference": "قانون مالیات‌های مستقیم، ماده ۱۰۰",
        "provenance": "reconstructed",
        "options": [
            {"position": 1, "text": "گزینه اول", "is_correct": False},
            {"position": 2, "text": "گزینه دوم", "is_correct": True},
            {"position": 3, "text": "گزینه سوم", "is_correct": False},
            {"position": 4, "text": "گزینه چهارم", "is_correct": False},
        ],
    }


def test_validator_normalizes_legacy_specialized_difficulty():
    result = validate_question_batch({"schema_version": 1, "questions": [sample_question()]})
    assert result[0]["difficulty"] == Question.Difficulty.SPECIALIST
    assert len(result[0]["options"]) == 4


@pytest.mark.parametrize("options", [
    sample_question()["options"][:3],
    [
        {"position": 1, "text": "الف", "is_correct": True},
        {"position": 2, "text": "ب", "is_correct": True},
        {"position": 3, "text": "پ", "is_correct": False},
        {"position": 4, "text": "ت", "is_correct": False},
    ],
])
def test_validator_rejects_invalid_option_structure(options):
    payload = sample_question()
    payload["options"] = options
    with pytest.raises(ValidationError):
        validate_question_batch([payload])


def test_validator_rejects_duplicate_prompts_in_same_batch():
    with pytest.raises(ValidationError):
        validate_question_batch([sample_question(), sample_question()])


@pytest.mark.django_db
def test_import_command_creates_only_drafts_and_revision_snapshots(tmp_path):
    owner = User.objects.create_user(phone_number="09120000111")
    owner.is_superuser = True
    owner.is_staff = True
    owner.save(update_fields=["is_superuser", "is_staff"])
    batch_file = tmp_path / "batch.json"
    batch_file.write_text(json.dumps({"schema_version": 1, "questions": [sample_question()]}, ensure_ascii=False), encoding="utf-8")

    call_command("import_draft_questions", str(batch_file), author_id=owner.pk)

    question = Question.objects.get(prompt="سؤال نمونه برای واردسازی")
    assert question.status == Question.Status.DRAFT
    assert question.difficulty == Question.Difficulty.SPECIALIST
    assert question.options.count() == 4
    assert question.options.filter(is_correct=True).count() == 1
    assert QuestionRevision.objects.filter(question=question, version=1).exists()


@pytest.mark.django_db
def test_import_command_dry_run_does_not_write_questions(tmp_path):
    owner = User.objects.create_user(phone_number="09120000112")
    owner.is_superuser = True
    owner.save(update_fields=["is_superuser"])
    batch_file = tmp_path / "batch.json"
    batch_file.write_text(json.dumps([sample_question()], ensure_ascii=False), encoding="utf-8")

    call_command("import_draft_questions", str(batch_file), author_id=owner.pk, dry_run=True)

    assert not Question.objects.filter(prompt="سؤال نمونه برای واردسازی").exists()


@pytest.mark.django_db
def test_import_command_rejects_non_owner_and_never_publishes(tmp_path):
    user = User.objects.create_user(phone_number="09120000113")
    batch_file = tmp_path / "batch.json"
    batch_file.write_text(json.dumps([sample_question()], ensure_ascii=False), encoding="utf-8")

    with pytest.raises(CommandError):
        call_command("import_draft_questions", str(batch_file), author_id=user.pk)

    assert not Question.objects.exists()

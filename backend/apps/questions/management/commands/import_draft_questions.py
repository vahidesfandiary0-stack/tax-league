import json
from pathlib import Path

from django.contrib.auth import get_user_model
from django.core.exceptions import ValidationError
from django.core.management.base import BaseCommand, CommandError
from django.db import transaction

from apps.questions.models import Question, QuestionOption, QuestionRevision
from apps.questions.validate_question_batch import validate_question_batch


class Command(BaseCommand):
    help = "اعتبارسنجی و واردسازی امن بسته سؤالات به‌صورت پیش‌نویس؛ بدون انتشار خودکار."

    def add_arguments(self, parser):
        parser.add_argument("json_file", type=Path)
        parser.add_argument("--author-id", type=int, required=True)
        parser.add_argument("--dry-run", action="store_true")

    def handle(self, *args, **options):
        file_path = options["json_file"]
        if not file_path.is_file():
            raise CommandError(f"فایل پیدا نشد: {file_path}")
        try:
            payload = json.loads(file_path.read_text(encoding="utf-8-sig"))
        except (OSError, UnicodeDecodeError, json.JSONDecodeError) as exc:
            raise CommandError(f"خواندن JSON ناموفق بود: {exc}") from exc

        User = get_user_model()
        try:
            author = User.objects.get(pk=options["author_id"])
        except User.DoesNotExist as exc:
            raise CommandError("کاربر نویسنده پیدا نشد.") from exc
        if not author.is_superuser:
            raise CommandError("واردسازی گروهی فقط با شناسه مالک (superuser) مجاز است.")

        existing = Question.objects.values_list("prompt", flat=True)
        try:
            records = validate_question_batch(payload, existing_prompts=existing)
        except ValidationError as exc:
            raise CommandError(str(exc)) from exc

        if options["dry_run"]:
            self.stdout.write(self.style.SUCCESS(
                f"اعتبارسنجی موفق: {len(records)} سؤال آماده ورود به‌صورت DRAFT؛ هیچ داده‌ای ذخیره نشد."
            ))
            return

        created = 0
        with transaction.atomic():
            for record in records:
                option_data = record.pop("options")
                question = Question.objects.create(
                    author=author,
                    status=Question.Status.DRAFT,
                    **record,
                )
                for option in option_data:
                    QuestionOption.objects.create(question=question, **option)
                QuestionRevision.objects.create(
                    question=question,
                    version=question.version,
                    snapshot={
                        "subject": question.subject,
                        "difficulty": question.difficulty,
                        "prompt": question.prompt,
                        "explanation": question.explanation,
                        "premium_analysis": question.premium_analysis,
                        "source_reference": question.source_reference,
                        "valid_from": question.valid_from.isoformat() if question.valid_from else None,
                        "valid_until": question.valid_until.isoformat() if question.valid_until else None,
                        "options": option_data,
                    },
                    changed_by=author,
                )
                created += 1

        self.stdout.write(self.style.SUCCESS(
            f"{created} سؤال به‌صورت پیش‌نویس وارد شد. هیچ سؤالی منتشر نشد."
        ))

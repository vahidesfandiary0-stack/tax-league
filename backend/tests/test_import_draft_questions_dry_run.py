from io import StringIO
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from django.core.management import call_command
from django.test import SimpleTestCase

from apps.questions.models import Question, QuestionOption, QuestionRevision


class ImportDraftQuestionsDryRunTests(SimpleTestCase):
    def test_dry_run_validates_batch_without_writing_any_records(self):
        batch_path = (
            Path(__file__).resolve().parents[1]
            / "data"
            / "question_batches"
            / "tax_facilitation_law_v1.json"
        )
        fake_author = SimpleNamespace(pk=1, is_superuser=True)
        fake_user_model = SimpleNamespace(
            objects=SimpleNamespace(get=lambda **kwargs: fake_author)
        )
        output = StringIO()

        with (
            patch(
                "apps.questions.management.commands.import_draft_questions.get_user_model",
                return_value=fake_user_model,
            ),
            patch.object(Question.objects, "values_list", return_value=[]),
            patch.object(Question.objects, "create") as question_create,
            patch.object(QuestionOption.objects, "create") as option_create,
            patch.object(QuestionRevision.objects, "create") as revision_create,
        ):
            call_command(
                "import_draft_questions",
                str(batch_path),
                author_id=1,
                dry_run=True,
                stdout=output,
            )

        self.assertIn("اعتبارسنجی موفق: 4 سؤال", output.getvalue())
        self.assertIn("هیچ داده‌ای ذخیره نشد", output.getvalue())
        question_create.assert_not_called()
        option_create.assert_not_called()
        revision_create.assert_not_called()

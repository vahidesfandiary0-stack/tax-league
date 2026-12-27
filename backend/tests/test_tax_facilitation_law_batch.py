import json
from pathlib import Path

from django.test import SimpleTestCase

from apps.questions.validate_question_batch import validate_question_batch


class TaxFacilitationLawBatchTests(SimpleTestCase):
    def test_batch_is_valid_and_all_questions_have_four_options_and_sources(self):
        batch_path = (
            Path(__file__).resolve().parents[1]
            / "data"
            / "question_batches"
            / "tax_facilitation_law_v1.json"
        )
        payload = json.loads(batch_path.read_text(encoding="utf-8"))
        records = validate_question_batch(payload)

        self.assertEqual(len(records), 4)
        self.assertIn("کلیه اشخاص باقیمانده", records[0]["prompt"])
        self.assertIn("۱۴۰۲/۰۷/۰۱", records[0]["explanation"])
        self.assertIn("۱۴۰۲/۱۰/۰۱", records[0]["explanation"])
        self.assertIn("تبصره (۱)", records[3]["prompt"])
        self.assertIn("۱۵۰، ۱۰۰ و ۵۰", records[3]["explanation"])
        for record in records:
            self.assertTrue(record["source_reference"])
            self.assertEqual(len(record["options"]), 4)
            self.assertEqual(
                sum(option["is_correct"] for option in record["options"]),
                1,
            )
            self.assertTrue(record["explanation"])
            self.assertEqual(record["provenance"], "reconstructed")

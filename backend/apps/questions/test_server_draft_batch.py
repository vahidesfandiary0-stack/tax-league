import json
from pathlib import Path

from apps.questions.models import Question
from apps.questions.validate_question_batch import validate_question_batch


def test_recovered_three_question_file_is_valid_and_kept_as_draft_source():
    repository_root = Path(__file__).resolve().parents[3]
    batch_path = repository_root / "question_batches" / "drafts" / "raqtiva_three_draft_questions_import.json"
    payload = json.loads(batch_path.read_text(encoding="utf-8"))

    records = validate_question_batch(payload)

    assert len(records) == 3
    assert all(record["difficulty"] == Question.Difficulty.HARD for record in records)
    assert all(len(record["options"]) == 4 for record in records)
    assert all(sum(option["is_correct"] for option in record["options"]) == 1 for record in records)
    assert all(record["provenance"] == Question.Provenance.RECONSTRUCTED for record in records)

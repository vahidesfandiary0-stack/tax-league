import hashlib
from unittest.mock import patch

import pytest

from apps.regulations.services.archive_store import store_private_pdf


def test_private_pdf_storage_rejects_non_pdf_bytes():
    with pytest.raises(ValueError):
        store_private_pdf(b"not a pdf", hashlib.sha256(b"not a pdf").hexdigest())


def test_private_pdf_storage_rejects_invalid_digest():
    with pytest.raises(ValueError):
        store_private_pdf(b"%PDF-1.7 test", "../outside")


def test_private_pdf_storage_rejects_digest_mismatch():
    with pytest.raises(ValueError):
        store_private_pdf(b"%PDF-1.7 test", "0" * 64)


def test_private_pdf_storage_reuses_existing_content_addressed_file():
    content = b"%PDF-1.7 test"
    digest = hashlib.sha256(content).hexdigest()
    with (
        patch("apps.regulations.services.archive_store._storage.exists", return_value=True),
        patch("apps.regulations.services.archive_store._storage.save") as save,
    ):
        result = store_private_pdf(content, digest)

    assert result == (f"{digest[:2]}/{digest}.pdf", False)
    save.assert_not_called()

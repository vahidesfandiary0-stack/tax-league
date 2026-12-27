import sys
from types import SimpleNamespace

from apps.regulations.services import extractor


class FakePage:
    def __init__(self, text):
        self.text = text
        self.calls = 0

    def extract_text(self):
        self.calls += 1
        return self.text


def install_reader(monkeypatch, pages):
    reader = SimpleNamespace(pages=pages, is_encrypted=False)
    monkeypatch.setitem(
        sys.modules,
        "pypdf",
        SimpleNamespace(PdfReader=lambda *args, **kwargs: reader),
    )
    return reader


def test_pdf_extraction_rejects_excessive_page_count(monkeypatch):
    pages = [FakePage("متن") for _ in range(extractor.MAX_PDF_PAGES + 1)]
    install_reader(monkeypatch, pages)

    result = extractor.extract_pdf_text(b"%PDF-test")

    assert result["method"] == "pypdf_failed"
    assert result["content"] == ""
    assert "سقف مجاز" in result["metadata"]["error"]
    assert all(page.calls == 0 for page in pages)


def test_pdf_extraction_caps_text_per_page_and_total(monkeypatch):
    pages = [
        FakePage("x" * (extractor.MAX_PAGE_TEXT_CHARS + 10))
        for _ in range(25)
    ]
    install_reader(monkeypatch, pages)

    result = extractor.extract_pdf_text(b"%PDF-test")

    assert len(result["content"]) <= extractor.MAX_EXTRACTED_TEXT_CHARS
    assert result["metadata"]["text_truncated"] is True
    assert result["metadata"]["page_count"] == 25

from io import BytesIO


MAX_PDF_PAGES = 500
MAX_EXTRACTED_TEXT_CHARS = 2_000_000
MAX_PAGE_TEXT_CHARS = 100_000


def extract_pdf_text(pdf_bytes):
    """Extract bounded searchable text; scanned/image-only PDFs remain unreviewed."""
    try:
        from pypdf import PdfReader

        reader = PdfReader(BytesIO(pdf_bytes), strict=False)
        page_count = len(reader.pages)
        if page_count > MAX_PDF_PAGES:
            raise ValueError(
                f"تعداد صفحات PDF از سقف مجاز ({MAX_PDF_PAGES}) بیشتر است."
            )

        pages = []
        total_chars = 0
        for page in reader.pages:
            remaining = MAX_EXTRACTED_TEXT_CHARS - total_chars
            if remaining <= 0:
                break
            page_text = page.extract_text() or ""
            bounded_text = page_text[: min(MAX_PAGE_TEXT_CHARS, remaining)]
            if bounded_text.strip():
                pages.append(bounded_text.strip())
                total_chars += len(bounded_text)

        text = "\n\n".join(pages)
        quality = min(100, len(text) // 40) if text else 0
        return {
            "content": text,
            "method": "pypdf",
            "quality": quality,
            "metadata": {
                "page_count": page_count,
                "encrypted": bool(reader.is_encrypted),
                "text_truncated": total_chars >= MAX_EXTRACTED_TEXT_CHARS,
            },
        }
    except Exception as exc:
        return {
            "content": "",
            "method": "pypdf_failed",
            "quality": 0,
            "metadata": {"error": str(exc)[:500]},
        }

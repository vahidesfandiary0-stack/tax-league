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
        text_truncated = False
        for page in reader.pages:
            remaining = MAX_EXTRACTED_TEXT_CHARS - total_chars
            if remaining <= 0:
                text_truncated = True
                break
            page_text = page.extract_text() or ""
            page_text = page_text.strip()
            separator_size = 2 if pages else 0
            available = max(0, remaining - separator_size)
            page_limit = min(MAX_PAGE_TEXT_CHARS, available)
            bounded_text = page_text[:page_limit]
            if len(page_text) > len(bounded_text):
                text_truncated = True
            if bounded_text:
                pages.append(bounded_text)
                total_chars += separator_size + len(bounded_text)
            if total_chars >= MAX_EXTRACTED_TEXT_CHARS:
                text_truncated = text_truncated or page is not reader.pages[-1]
                break

        text = "\n\n".join(pages)
        quality = min(100, len(text) // 40) if text else 0
        return {
            "content": text,
            "method": "pypdf",
            "quality": quality,
            "metadata": {
                "page_count": page_count,
                "encrypted": bool(reader.is_encrypted),
                "text_truncated": text_truncated,
            },
        }
    except Exception as exc:
        return {
            "content": "",
            "method": "pypdf_failed",
            "quality": 0,
            "metadata": {"error": str(exc)[:500]},
        }

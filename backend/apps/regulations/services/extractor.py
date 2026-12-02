from io import BytesIO


def extract_pdf_text(pdf_bytes):
    """Extract searchable text; scanned/image-only PDFs remain unreviewed and empty."""
    try:
        from pypdf import PdfReader

        reader = PdfReader(BytesIO(pdf_bytes), strict=False)
        pages = []
        for page in reader.pages:
            pages.append(page.extract_text() or "")
        text = "\n\n".join(part.strip() for part in pages if part and part.strip())
        quality = min(100, len(text) // 40) if text else 0
        return {
            "content": text,
            "method": "pypdf",
            "quality": quality,
            "metadata": {
                "page_count": len(reader.pages),
                "encrypted": bool(reader.is_encrypted),
            },
        }
    except Exception as exc:
        return {
            "content": "",
            "method": "pypdf_failed",
            "quality": 0,
            "metadata": {"error": str(exc)[:500]},
        }

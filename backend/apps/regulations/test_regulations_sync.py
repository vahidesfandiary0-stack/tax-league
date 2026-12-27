from unittest.mock import patch

import pytest
from django.core.management import call_command

from apps.regulations.models import (
    RegulationChange,
    RegulationDocument,
    RegulationSource,
    RegulationVersion,
)


@pytest.mark.django_db
def test_regulations_sync_stores_private_pdf_and_records_new_version():
    source = RegulationSource.objects.create(
        name="منبع آزمایشی",
        base_url="https://example.gov.ir/regulations/",
    )
    html = '<html><a href="/files/law-1.pdf">قانون نمونه</a></html>'.encode("utf-8")
    pdf = b"%PDF-1.7\nminimal test fixture"
    def fake_fetch(url, max_bytes=0, timeout=20):
        if url == source.base_url:
            return html, "text/html; charset=utf-8"
        if url == "https://example.gov.ir/files/law-1.pdf":
            return pdf, "application/pdf"
        raise AssertionError(f"unexpected URL: {url}")

    with (
        patch("apps.regulations.management.commands.regulations_sync.fetch_url", side_effect=fake_fetch),
        patch("apps.regulations.management.commands.regulations_sync.store_private_pdf", return_value=("ab/test.pdf", True)),
        patch(
            "apps.regulations.management.commands.regulations_sync.extract_pdf_text",
            return_value={
                "content": "متن استخراج‌شده قانون نمونه",
                "method": "pypdf",
                "quality": 72,
                "metadata": {"page_count": 1, "encrypted": False},
            },
        ),
    ):
        call_command("regulations_sync", source_id=source.pk, force=True)
        call_command("regulations_sync", source_id=source.pk, force=True)

    document = RegulationDocument.objects.get(source=source)
    assert document.title == "قانون نمونه"
    assert document.legal_status == RegulationDocument.LegalStatus.UNKNOWN
    assert document.latest_version == 1
    version = RegulationVersion.objects.get(document=document)
    assert version.original_file.name == "ab/test.pdf"
    assert version.content == "متن استخراج‌شده قانون نمونه"
    assert version.is_reviewed is False
    change = RegulationChange.objects.get(document=document)
    assert change.change_type == RegulationChange.ChangeType.NEW
    assert change.review_status == RegulationChange.ReviewStatus.PENDING
    assert change.new_version == version
    assert document.versions.count() == 1


@pytest.mark.django_db
def test_regulations_sync_fetches_only_same_host_https_pdf_links():
    source = RegulationSource.objects.create(
        name="منبع امن",
        base_url="https://example.gov.ir/list/",
    )
    html = (
        b'<a href="https://attacker.example/file.pdf">external</a>'
        b'<a href="http://example.gov.ir/file.pdf">insecure</a>'
        b'<a href="/local.pdf">local</a>'
    )
    pdf = b"%PDF-1.7\\nlocal test"
    def fake_fetch(url, max_bytes=0, timeout=20):
        if url == source.base_url:
            return html, "text/html"
        if url == "https://example.gov.ir/local.pdf":
            return pdf, "application/pdf"
        raise AssertionError(f"unsafe URL was fetched: {url}")

    with (
        patch("apps.regulations.management.commands.regulations_sync.fetch_url", side_effect=fake_fetch) as fetch,
        patch("apps.regulations.management.commands.regulations_sync.store_private_pdf", return_value=("ab/local.pdf", True)),
        patch(
            "apps.regulations.management.commands.regulations_sync.extract_pdf_text",
            return_value={"content": "", "method": "pypdf", "quality": 0, "metadata": {}},
        ),
    ):
        call_command("regulations_sync", source_id=source.pk, force=True)

    assert fetch.call_count == 2
    assert fetch.call_args_list[0].args[0] == source.base_url
    assert fetch.call_args_list[1].args[0] == "https://example.gov.ir/local.pdf"
    assert RegulationDocument.objects.filter(source=source).count() == 1
    assert source.__class__.objects.get(pk=source.pk).last_success_at is not None


@pytest.mark.django_db
def test_regulations_sync_respects_check_interval_without_force():
    source = RegulationSource.objects.create(
        name="منبع زمان‌بندی",
        base_url="https://example.gov.ir/list/",
    )
    from django.utils import timezone
    source.last_checked_at = timezone.now()
    source.save(update_fields=["last_checked_at"])

    with patch("apps.regulations.management.commands.regulations_sync.fetch_url") as fetch:
        call_command("regulations_sync", source_id=source.pk)

    fetch.assert_not_called()

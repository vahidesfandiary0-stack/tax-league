from unittest.mock import patch

import pytest
from django.core.management import call_command
from django.core.management.base import CommandError

from apps.regulations.models import RegulationDocument, RegulationSource


@pytest.mark.django_db
def test_regulations_scan_lists_same_host_pdf_links_without_persisting_documents(capsys):
    source = RegulationSource.objects.create(
        name="منبع اسکن آزمایشی",
        base_url="https://example.gov.ir/list/",
    )
    html = (
        '<a href="/law.pdf">قانون نمونه</a>'
        '<a href="https://outside.example/other.pdf">خارجی</a>'
        '<a href="http://example.gov.ir/insecure.pdf">ناامن</a>'
    ).encode("utf-8")
    with patch(
        "apps.regulations.management.commands.regulations_scan.fetch_url",
        return_value=(html, "text/html"),
    ) as fetch:
        call_command("regulations_scan", source_id=source.pk)

    fetch.assert_called_once_with(source.base_url, max_bytes=2 * 1024 * 1024)
    output = capsys.readouterr().out
    assert "قانون نمونه" in output
    assert "https://example.gov.ir/law.pdf" in output
    assert "outside.example" not in output
    assert "insecure.pdf" not in output
    assert RegulationDocument.objects.count() == 0


@pytest.mark.django_db
def test_regulations_scan_json_reports_source_errors(capsys):
    source = RegulationSource.objects.create(
        name="منبع ناموفق",
        base_url="https://example.gov.ir/list/",
    )
    with patch(
        "apps.regulations.management.commands.regulations_scan.fetch_url",
        side_effect=ValueError("منبع در دسترس نیست"),
    ):
        call_command("regulations_scan", source_id=source.pk, as_json=True)

    output = capsys.readouterr().out
    assert '"source_id":' in output
    assert '"error": "منبع در دسترس نیست"' in output


@pytest.mark.django_db
def test_regulations_scan_rejects_unknown_source_id():
    with pytest.raises(CommandError):
        call_command("regulations_scan", source_id=987654)

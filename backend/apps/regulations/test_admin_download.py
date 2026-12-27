from io import BytesIO
from unittest.mock import patch

import pytest
from django.contrib.auth import get_user_model
from django.urls import reverse

from apps.regulations.models import RegulationDocument, RegulationSource, RegulationVersion


@pytest.mark.django_db
def test_original_regulation_pdf_download_requires_staff_and_model_permission(client):
    user_model = get_user_model()
    source = RegulationSource.objects.create(
        name="منبع آزمون دسترسی",
        base_url="https://example.gov.ir/",
    )
    document = RegulationDocument.objects.create(
        source=source,
        title="قانون آزمون",
        original_url="https://example.gov.ir/law.pdf",
    )
    version = RegulationVersion.objects.create(
        document=document,
        version_number=1,
        content_sha256="a" * 64,
        original_file="a1/a1.pdf",
    )
    url = reverse(
        "admin:regulationversion_download_original",
        args=[version.pk],
    )

    ordinary_user = user_model.objects.create_user(
        phone_number="09120000001",
        is_staff=False,
    )
    client.force_login(ordinary_user)
    response = client.get(url)
    assert response.status_code in (302, 403)

    staff_user = user_model.objects.create_user(
        phone_number="09120000002",
        is_staff=True,
        is_superuser=False,
    )
    client.force_login(staff_user)
    response = client.get(url)
    assert response.status_code == 404

    admin_user = user_model.objects.create_superuser(
        phone_number="09120000003",
        password="test-password",
    )
    client.force_login(admin_user)
    with patch(
        "django.db.models.fields.files.FieldFile.open",
        return_value=BytesIO(b"%PDF-test"),
    ):
        response = client.get(url)

    assert response.status_code == 200
    assert response["Content-Type"] == "application/pdf"
    assert response["Content-Disposition"].startswith("attachment;")
    assert b"".join(response.streaming_content) == b"%PDF-test"

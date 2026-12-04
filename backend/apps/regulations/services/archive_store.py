import hashlib
from pathlib import Path

from django.core.files.base import ContentFile

from apps.regulations.storage import PrivateRegulationStorage


_storage = PrivateRegulationStorage()


def sha256_bytes(content):
    return hashlib.sha256(content).hexdigest()


def store_private_pdf(content, digest):
    if not content.startswith(b"%PDF-"):
        raise ValueError("محتوای دریافتی PDF معتبر نیست.")
    filename = f"{digest[:2]}/{digest}.pdf"
    return _storage.save(filename, ContentFile(content))

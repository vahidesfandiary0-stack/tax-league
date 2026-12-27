import hashlib
import hmac
import re

from django.core.files.base import ContentFile

from apps.regulations.storage import PrivateRegulationStorage


_storage = PrivateRegulationStorage()
_SHA256_RE = re.compile(r"^[0-9a-f]{64}$")


def sha256_bytes(content):
    return hashlib.sha256(content).hexdigest()


def store_private_pdf(content, digest):
    if not isinstance(content, bytes) or not content.startswith(b"%PDF-"):
        raise ValueError("محتوای دریافتی PDF معتبر نیست.")
    if not isinstance(digest, str) or not _SHA256_RE.fullmatch(digest):
        raise ValueError("شناسه محتوای PDF معتبر نیست.")
    if not hmac.compare_digest(sha256_bytes(content), digest):
        raise ValueError("شناسه محتوای PDF با فایل دریافتی مطابقت ندارد.")
    filename = f"{digest[:2]}/{digest}.pdf"
    if _storage.exists(filename):
        return filename, False
    return _storage.save(filename, ContentFile(content)), True


def delete_private_file(name):
    if name:
        _storage.delete(name)

from django.conf import settings
from django.core.files.storage import FileSystemStorage
from django.utils.deconstruct import deconstructible


@deconstructible
class PrivateRegulationStorage(FileSystemStorage):
    """Persist originals on a dedicated private volume, never on a public route."""

    def __init__(self):
        super().__init__(
            location=str(settings.BASE_DIR / "private_regulations"),
            base_url=None,
            file_permissions_mode=0o600,
            directory_permissions_mode=0o700,
        )

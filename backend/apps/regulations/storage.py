from django.conf import settings
from django.core.files.storage import FileSystemStorage
from django.utils.deconstruct import deconstructible


@deconstructible
class PrivateRegulationStorage(FileSystemStorage):
    """Store original legal PDFs outside MEDIA_ROOT; downloads must go through admin."""

    def __init__(self):
        super().__init__(
            location=str(settings.BASE_DIR / "private_regulations"),
            base_url="/__private_regulations_not_public__/",
        )

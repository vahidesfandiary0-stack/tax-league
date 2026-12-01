from django.test import TestCase

from .models import AcademySource


class AcademySourceChoiceIntegrityTests(TestCase):
    def test_all_stored_source_types_match_declared_choices(self):
        allowed = {value for value, _label in AcademySource.SourceType.choices}
        invalid = set(
            AcademySource.objects.exclude(source_type__in=allowed)
            .values_list("source_type", flat=True)
            .distinct()
        )
        self.assertEqual(invalid, set())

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


class AcademyInheritanceDepositScopeTests(TestCase):
    def test_three_percent_deposit_example_specifies_a_licensed_bank(self):
        from .models import AcademyContent, AcademyQuizQuestion

        content = AcademyContent.objects.get(
            slug="direct-tax-inheritance-tax-asset-categories-and-heir-classes"
        )
        question = AcademyQuizQuestion.objects.get(content=content, position=4)
        self.assertIn("مجاز از بانک مرکزی", question.prompt)
        self.assertIn("فاقد مجوز بانک مرکزی", content.body)
        self.assertFalse(question.is_active)
        self.assertFalse(content.is_active)

"""Legacy compatibility endpoint for the retired exam focus mode."""


def get_exam_focus_state(now=None):
    """Focus mode is permanently disabled; keep the API response backward-compatible."""
    return {
        "active": False,
        "ends_at": None,
        "exam_title": None,
        "exam_id": None,
    }

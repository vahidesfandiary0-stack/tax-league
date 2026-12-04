import json
from functools import lru_cache
from pathlib import Path

DATA_FILE = Path(__file__).resolve().parent / "data" / "iran_locations_1404.json"

@lru_cache(maxsize=1)
def location_data():
    with DATA_FILE.open(encoding="utf-8") as stream:
        return json.load(stream)

def get_provinces():
    return location_data()["provinces"]

def get_cities(province):
    return location_data()["cities_by_province"].get(province, [])

def is_valid_location(province, city):
    return province in get_provinces() and city in get_cities(province)

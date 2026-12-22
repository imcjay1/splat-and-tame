#!/usr/bin/env python3
"""Fills Config.Icons and Pets/VariantSpec with the store animals' ids. Run from the repo root after upload:
    python3 -I tools/studio/world/Store12/apply_ids.py ids.json
ids.json: { "Dribbles": { "base": 1, "icon": 2, "shiny": 3, "gold": 4 }, ... }. The same script as set 3, other animals."""
import importlib.util, os
here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("set3_ids", os.path.join(here, "..", "Set3", "apply_ids.py"))
ids = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ids)
ids.IDS = "Dribbles Rollodillo Astrotter Sledgehog Blendle Swatchtail".split()
if __name__ == "__main__":
    ids.main()

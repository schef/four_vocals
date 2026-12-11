import json
import unittest
from pathlib import Path

from scripts.extract_bar_positions import build_output, extract_bar_x_positions


class BarPositionTests(unittest.TestCase):
    def test_boundaries_form_intervals(self):
        self.assertEqual(
            build_output([10.0, 20.0, 35.0]),
            {"bars": [
                {"bar_number": 1, "x": 10.0},
                {"bar_number": 2, "x": 20.0},
            ], "score_end_x": 35.0},
        )

    def test_insufficient_boundaries(self):
        self.assertEqual(build_output([]), {"bars": []})
        self.assertEqual(build_output([10.0]), {"bars": []})

    def test_current_song_matches_svg_boundaries(self):
        song_dir = Path(__file__).resolve().parents[1] / "songs" / "001"
        metadata = json.loads((song_dir / "score.json").read_text())
        positions = extract_bar_x_positions((song_dir / "score.svg").read_text())
        self.assertEqual(metadata["bars"], build_output(positions)["bars"])
        self.assertEqual(len(metadata["bars"]), 70)
        self.assertEqual(metadata["score_end_x"], build_output(positions)["score_end_x"])
        self.assertEqual(metadata["score_end_x"], 14139.3268)


if __name__ == "__main__":
    unittest.main()

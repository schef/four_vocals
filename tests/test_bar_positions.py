import json
import unittest
from pathlib import Path

from scripts.extract_bar_positions import build_output, extract_bar_x_positions


class BarPositionTests(unittest.TestCase):
    def test_direct_coordinates_and_inherited_transforms(self):
        svg = '''<svg xmlns="http://www.w3.org/2000/svg">
          <g transform="translate(10,-654.85)">
            <polyline points="0,10 0,30" class="BarLine"/>
            <polyline points="100,10 100,30" class="BarLine"/>
            <polyline points="100,50 100,70" class="BarLine"/>
            <polyline points="200,10 200,30" class="BarLine"/>
            <polyline points="202,10 202,30" class="BarLine"/>
          </g>
        </svg>'''
        self.assertEqual(extract_bar_x_positions(svg), [10.0, 110.0, 210.0])

    def test_nested_transform_order(self):
        svg = '''<svg xmlns="http://www.w3.org/2000/svg">
          <g transform="translate(10 0) scale(2)">
            <line class="BarLine" x1="1e2" y1="0" x2="1e2" y2="20"
              transform="matrix(1,0,0,1,5,0)"/>
          </g>
        </svg>'''
        self.assertEqual(extract_bar_x_positions(svg), [220.0])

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

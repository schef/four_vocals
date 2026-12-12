import json
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from scripts.pack_fvsong import build_manifest, pack_song


class FvsongTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.song_dir = self.root / "song"
        self.song_dir.mkdir()
        self.output = self.root / "test.fvsong"
        self.metadata = {
            "title": "Test song",
            "tempo": "120",
            "beats_per_bar": 4,
            "bars": [{"bar_number": 1, "x": 0}, {"bar_number": 2, "x": 100}],
            "score_end_x": 200,
            "marks": [{"bar_number": 1, "name": "A"}],
            "audio_start_position": "0:0",
        }
        self.write_metadata()
        (self.song_dir / "score.svg").write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 100"/>',
            encoding="utf-8",
        )
        # Container signature is sufficient for the packer's checks; these
        # bytes are a fixture, not a decodable audio sample.
        (self.song_dir / "soprano.ogg").write_bytes(b"OggS fixture")

    def write_metadata(self):
        (self.song_dir / "score.json").write_text(json.dumps(self.metadata), encoding="utf-8")

    def test_package_contains_only_manifest_and_referenced_assets(self):
        (self.song_dir / "soprano_80.ogg").write_bytes(b"OggS slower fixture")
        (self.song_dir / "soprano_120.ogg").write_bytes(b"OggS faster fixture")
        (self.song_dir / "unrelated.mp3").write_bytes(b"not included")
        manifest = pack_song(self.song_dir, self.output)
        self.assertEqual(manifest["version"], 1)
        self.assertEqual(manifest["song_version"], "1.0.0")
        self.assertEqual(manifest["timing"], {"bpm": 120.0, "beats_per_bar": 4})
        self.assertEqual(manifest["score"]["score_end_x"], 200)
        self.assertEqual([variant["speed"] for variant in manifest["tracks"][0]["variants"]], [1.0, 1.2, 0.8])
        self.assertNotIn("audio_start_position", json.dumps(manifest))
        self.assertNotIn("start_beat", json.dumps(manifest))
        self.assertNotIn("offset_seconds", json.dumps(manifest))
        with zipfile.ZipFile(self.output) as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(set(archive.namelist()), {
                "manifest.json", "score.svg", "audio/soprano.ogg", "audio/soprano_80.ogg", "audio/soprano_120.ogg",
            })
            self.assertEqual(json.loads(archive.read("manifest.json")), manifest)
            for path, archive_path in build_manifest(self.song_dir)[1]:
                self.assertEqual(archive.read(archive_path), path.read_bytes())

    def test_nonzero_offsets_are_rejected(self):
        for value in ("1:0", {"bar": 1, "beat": 0}, {"bar_number": 2}, {"beat": 1}):
            with self.subTest(value=value):
                self.metadata["audio_start_position"] = value
                self.write_metadata()
                with self.assertRaisesRegex(ValueError, "no audio offsets"):
                    pack_song(self.song_dir, self.output)
                self.assertFalse(self.output.exists())

    def test_song_version_is_separate_from_format_version(self):
        self.metadata["song_version"] = "2.3.4"
        self.write_metadata()
        manifest = pack_song(self.song_dir, self.output)
        self.assertEqual(manifest["version"], 1)
        self.assertEqual(manifest["song_version"], "2.3.4")
        with zipfile.ZipFile(self.output) as archive:
            self.assertEqual(json.loads(archive.read("manifest.json"))["song_version"], "2.3.4")

    def test_invalid_song_versions_are_rejected(self):
        for value in ("", "  ", None, 1, False):
            with self.subTest(value=value):
                self.metadata["song_version"] = value
                self.write_metadata()
                with self.assertRaisesRegex(ValueError, "song_version"):
                    build_manifest(self.song_dir)

    def test_zero_legacy_object_offset_is_accepted(self):
        self.metadata["audio_start_position"] = {"bar_number": 1, "beat": 0}
        self.write_metadata()
        pack_song(self.song_dir, self.output)

    def test_invalid_meter_and_geometry_are_rejected(self):
        cases = [
            ("beats_per_bar", 0), ("beats_per_bar", 2.5), ("beats_per_bar", True),
            ("tempo", "nan"), ("score_end_x", 100), ("score_end_x", 201),
            ("bars", [{"bar_number": 1, "x": 100}, {"bar_number": 2, "x": 50}]),
            ("marks", [{"bar_number": 99, "name": "missing bar"}]),
        ]
        for key, value in cases:
            with self.subTest(key=key, value=value):
                original = self.metadata[key]
                self.metadata[key] = value
                self.write_metadata()
                with self.assertRaises(ValueError):
                    build_manifest(self.song_dir)
                self.metadata[key] = original

    def test_missing_normal_speed_is_rejected(self):
        (self.song_dir / "alt_80.ogg").write_bytes(b"OggS fixture")
        with self.assertRaisesRegex(ValueError, "normal-speed"):
            build_manifest(self.song_dir)

    def test_existing_package_requires_overwrite(self):
        self.output.write_bytes(b"existing package")
        with self.assertRaises(FileExistsError):
            pack_song(self.song_dir, self.output)
        self.assertEqual(self.output.read_bytes(), b"existing package")
        pack_song(self.song_dir, self.output, overwrite=True)
        self.assertTrue(zipfile.is_zipfile(self.output))

    def test_failed_write_preserves_previous_package(self):
        self.output.write_bytes(b"existing package")
        with patch("zipfile.ZipFile.write", side_effect=OSError("write failed")):
            with self.assertRaises(OSError):
                pack_song(self.song_dir, self.output, overwrite=True)
        self.assertEqual(self.output.read_bytes(), b"existing package")
        self.assertEqual(list(self.root.glob("*.tmp")), [])

    def test_current_song_has_six_tracks_and_eighteen_variants(self):
        song_dir = Path(__file__).resolve().parents[1] / "songs" / "001"
        manifest, assets = build_manifest(song_dir)
        self.assertEqual(len(manifest["tracks"]), 6)
        self.assertEqual(sum(len(track["variants"]) for track in manifest["tracks"]), 18)
        self.assertEqual(len(assets), 19)
        self.assertEqual(len(manifest["score"]["bars"]), 70)


if __name__ == "__main__":
    unittest.main()

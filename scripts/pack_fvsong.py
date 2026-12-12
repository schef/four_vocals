#!/usr/bin/env python3
"""Package an existing Four Vocals song directory as a version-1 .fvsong ZIP."""

import argparse
import json
import math
import os
import tempfile
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path


TRACKS = (
    ("soprano", "Soprano", "vocal"),
    ("alt", "Alto", "vocal"),
    ("tenor", "Tenor", "vocal"),
    ("bass", "Bass", "vocal"),
    ("backing_track", "Backing track", "backing"),
    ("original_voices", "Original voices", "reference"),
)
VARIANTS = ((1.0, ""), (1.2, "_120"), (0.8, "_80"), (0.6, "_60"))


def finite_number(value, name: str) -> float:
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ValueError(f"{name} must be a number")
    if not math.isfinite(value):
        raise ValueError(f"{name} must be finite")
    return float(value)


def validate_legacy_offsets(metadata: dict, bars: list) -> None:
    """Do not silently discard timing corrections when converting old metadata."""
    keys = ["audio_start_position"] + [f"{track[0]}_start_position" for track in TRACKS]
    for key in keys:
        value = metadata.get(key, "0:0")
        if isinstance(value, str):
            is_zero = value == "0:0"
        elif isinstance(value, dict):
            bar = value.get("bar", 0)
            if "bar_number" in value:
                bar = 0 if value["bar_number"] == bars[0]["bar_number"] else -1
            is_zero = bar == 0 and value.get("beat", 0) == 0
        else:
            is_zero = False
        if not is_zero:
            raise ValueError(f"{key} is nonzero or invalid; .fvsong v1 has no audio offsets")
    for key in ("start_offset", "start_beat", "offset_seconds"):
        if key in metadata and metadata[key] != 0:
            raise ValueError(f"{key} is nonzero; .fvsong v1 has no audio offsets")


def build_manifest(song_dir: Path) -> tuple[dict, list[tuple[Path, str]]]:
    metadata = json.loads((song_dir / "score.json").read_text(encoding="utf-8"))
    if not isinstance(metadata, dict):
        raise ValueError("score.json must contain an object")
    title = metadata.get("title")
    if not isinstance(title, str) or not title.strip():
        raise ValueError("title must be a nonempty string")
    song_version = metadata.get("song_version", "1.0.0")
    if not isinstance(song_version, str) or not song_version.strip():
        raise ValueError("song_version must be a nonempty string")
    # Existing song metadata stores tempo as a string.
    tempo_value = metadata.get("tempo")
    if isinstance(tempo_value, str):
        tempo_value = float(tempo_value)
    bpm = finite_number(tempo_value, "tempo")
    beats_per_bar = finite_number(metadata.get("beats_per_bar"), "beats_per_bar")
    if bpm <= 0 or beats_per_bar <= 0 or not beats_per_bar.is_integer():
        raise ValueError("tempo must be positive and beats_per_bar must be a positive integer")

    svg_path = song_dir / "score.svg"
    svg = ET.parse(svg_path).getroot()
    if svg.tag != "{http://www.w3.org/2000/svg}svg":
        raise ValueError("score.svg must be an SVG document")
    view_box = [float(part) for part in svg.attrib.get("viewBox", "").replace(",", " ").split()]
    if len(view_box) != 4 or not all(math.isfinite(value) for value in view_box):
        raise ValueError("score.svg needs a finite four-number viewBox")
    left, top, width, height = view_box
    if left != 0 or top != 0 or width <= 0 or height <= 0:
        raise ValueError("score.svg needs a zero-origin viewBox with positive dimensions")

    source_bars = metadata.get("bars")
    if not isinstance(source_bars, list) or not source_bars:
        raise ValueError("bars must be a nonempty array")
    bars = []
    numbers = set()
    previous_x = -1.0
    for bar in source_bars:
        if not isinstance(bar, dict):
            raise ValueError("Each bar must be an object")
        number = bar.get("bar_number")
        if isinstance(number, bool) or not isinstance(number, int) or number in numbers:
            raise ValueError("bar_number must be a unique integer")
        x = finite_number(bar.get("x"), "bar x")
        if x < 0 or x <= previous_x or x >= width:
            raise ValueError("Bar coordinates must increase strictly within the SVG viewBox")
        bars.append({"bar_number": number, "x": x})
        numbers.add(number)
        previous_x = x
    end_x = finite_number(metadata.get("score_end_x"), "score_end_x")
    if not previous_x < end_x <= width:
        raise ValueError("score_end_x must follow the last bar and lie within the SVG viewBox")

    source_marks = metadata.get("marks", [])
    if not isinstance(source_marks, list):
        raise ValueError("marks must be an array")
    marks = []
    for mark in source_marks:
        if not isinstance(mark, dict):
            raise ValueError("Each mark must be an object")
        number = mark.get("bar_number")
        name = mark.get("name")
        if isinstance(number, bool) or not isinstance(number, int) or number not in numbers:
            raise ValueError("Each mark must reference an existing bar_number")
        if not isinstance(name, str) or not name.strip():
            raise ValueError("Mark names must be nonempty strings")
        marks.append({"bar_number": number, "name": name})
    validate_legacy_offsets(metadata, bars)

    assets = [(svg_path, "score.svg")]
    tracks = []
    for track_id, name, role in TRACKS:
        variants = []
        for speed, suffix in VARIANTS:
            path = song_dir / f"{track_id}{suffix}.ogg"
            if not path.exists():
                continue
            with path.open("rb") as audio:
                if audio.read(4) != b"OggS":
                    raise ValueError(f"{path} is not an OGG container")
            archive_path = f"audio/{path.name}"
            variants.append({"speed": speed, "file": archive_path})
            assets.append((path, archive_path))
        if variants:
            if variants[0]["speed"] != 1.0:
                raise ValueError(f"{track_id} needs a normal-speed OGG file")
            tracks.append({"id": track_id, "name": name, "role": role, "variants": variants})
    if not tracks:
        raise ValueError("At least one audio track is required")

    manifest = {
        "format": "four-vocals-song",
        "version": 1,
        "song_version": song_version.strip(),
        "title": title,
        "timing": {"bpm": bpm, "beats_per_bar": int(beats_per_bar)},
        "score": {
            "file": "score.svg",
            "layout": "horizontal",
            "bars": bars,
            "score_end_x": end_x,
        },
        "marks": marks,
        "tracks": tracks,
    }
    return manifest, assets


def pack_song(song_dir: Path, output: Path, overwrite: bool = False) -> dict:
    if output.suffix.lower() != ".fvsong":
        raise ValueError("Output filename must end in .fvsong")
    if output.exists() and not overwrite:
        raise FileExistsError(f"{output} already exists; use --overwrite to replace it")
    manifest, assets = build_manifest(song_dir)
    # Build beside the destination, then publish the complete archive atomically.
    with tempfile.NamedTemporaryFile(dir=output.parent, suffix=".tmp", delete=False) as temporary:
        temporary_path = Path(temporary.name)
    try:
        with zipfile.ZipFile(temporary_path, "w") as archive:
            archive.writestr(
                "manifest.json", json.dumps(manifest, indent=2, allow_nan=False) + "\n",
                compress_type=zipfile.ZIP_DEFLATED,
            )
            for path, archive_path in assets:
                compression = zipfile.ZIP_STORED if path.suffix == ".ogg" else zipfile.ZIP_DEFLATED
                archive.write(path, archive_path, compress_type=compression)
        if overwrite:
            os.replace(temporary_path, output)
        else:
            # Exclusive publication also protects against concurrent packers.
            os.link(temporary_path, output)
    finally:
        temporary_path.unlink(missing_ok=True)
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("song_dir", type=Path, help="Directory containing score.json, score.svg, and OGG tracks")
    parser.add_argument("output", type=Path, help="Destination .fvsong file")
    parser.add_argument("--overwrite", action="store_true", help="Replace an existing package")
    args = parser.parse_args()
    try:
        manifest = pack_song(args.song_dir, args.output, args.overwrite)
    except (OSError, ValueError, ET.ParseError) as error:
        parser.exit(1, f"Cannot package song: {error}\n")
    print(f"Created {args.output}: {len(manifest['tracks'])} tracks, {len(manifest['score']['bars'])} bars")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

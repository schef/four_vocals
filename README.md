# Four Vocals

A Godot vocal-rehearsal app with soprano, alto, tenor, bass, backing-track,
and original-voice playback. It includes 100%, 80%, and 60% speed variants,
score navigation, rehearsal marks, and one-beat intonation previews.

## Requirements and running

- Godot 4.7 (validated with 4.7.2).
- Python 3.10+ and FFmpeg for the optional asset-generation scripts.

Open `project.godot` in Godot and run the project, or use:

```sh
godot --editor --path .
godot --path .
```

The entry scene is `source/view/main/main.tscn`. The current song is selected
by `song_directory` in `songs/song.gd`; there is no active song-selection UI.

## Song assets

Each song directory needs `score.svg`, `score.json`, and OGG files named
`soprano`, `alt`, `tenor`, `bass`, `backing_track`, and `original_voices`.
Each track needs a normal `.ogg` file plus `_80.ogg` and `_60.ogg` variants.
Generate these from correspondingly named MP3 files with:

```sh
python3 scripts/convert_audio_mp3_to_ogg.py songs/001
```

Existing outputs are skipped; pass `--overwrite` to regenerate them.
Missing input tracks are reported and skipped by the converter.

To extract barline x-coordinates from a single-system MuseScore SVG:

```sh
python3 scripts/extract_bar_positions.py songs/001/score.svg
```

The script prints a JSON `bars` array with one `x` per bar, plus a shared
`score_end_x`, all in SVG viewBox units. Each bar ends at the next bar's `x`;
the last ends at `score_end_x`. The final closing barline supplies that
endpoint rather than creating another bar.
Review the coordinates and numbering,
then incorporate it into `score.json`, preserving tempo, marks, and audio
offsets. Multi-system scores are not supported by this x-only layout.

`score.json` contains `tempo`, `beats_per_bar` (a positive integer), `bars`
(`bar_number` and `x`), `score_end_x`, optional `marks`
(`bar_number` and `name`), and optional audio start positions. Start positions
can be zero-based `"bar:beat"` strings, objects with `bar` and `beat`, or
objects with a displayed `bar_number` and zero-based `beat`. Track-specific
keys such as `soprano_start_position` override `audio_start_position`.
The current song declares `beats_per_bar: 4` in its metadata. Older files
without a meter use the default in `songs/song.gd`; invalid meter values also
fall back to that default. Older metadata without `score_end_x` remains
supported; its cursor stays at the final bar's start during that bar.
The shared legacy audio time offset remains configured in `songs/song.gd`.

## Checks

```sh
godot --headless --path . --editor --quit
godot --headless --path . --quit-after 90
godot --headless --path . --script tests/playback_regressions.gd
python3 -m unittest discover -s tests -p 'test_*.py'
ruff check scripts tests
```

The editor command imports resources and registers script classes before
running checks on a fresh checkout. Ruff is an optional Python lint tool.

## Android export

Install the export templates matching your Godot version and configure the
Android SDK and Java SDK in Godot's editor settings. Use the existing Android
preset in the Export dialog; it targets ARM64 and writes
`export/four_vocals.apk`. Configure signing credentials locally for your build.

Generated `.godot/` caches, local export outputs, signing keys, and Python
caches are ignored. Godot recreates its caches on import.

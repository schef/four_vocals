# Four Vocals song package — version 1

## Container

A `.fvsong` file is an unencrypted ZIP archive containing exactly one root
`manifest.json` and all score/audio files referenced by it. JSON is UTF-8.
ZIP entries may use Store or Deflate compression. OGG audio is already
compressed, so Store is recommended for it.

Paths in the manifest are case-sensitive, relative to the ZIP root, and use
`/` separators. They must identify files inside the archive, never URLs or
absolute paths. Empty path components, `.` and `..` components, backslashes,
duplicate ZIP entry names, and symbolic links are not allowed. Readers must
validate paths before extraction and apply limits to decompressed sizes.

Example layout:

```text
song.fvsong
├── manifest.json
├── score.svg
└── audio/
    ├── soprano.ogg
    ├── soprano_80.ogg
    ├── soprano_60.ogg
    └── ...
```

The manifest explicitly names each asset. Filenames are not used to infer
track identity or speed. The archive does not need `score.json`, MP3 source
files, Godot imports, or the notation project's source file.

## Manifest

This example describes two bars and one track:

```json
{
  "format": "four-vocals-song",
  "version": 1,
  "song_version": "1.0.0",
  "title": "Example song",
  "timing": {
    "bpm": 144,
    "beats_per_bar": 4
  },
  "score": {
    "file": "score.svg",
    "layout": "horizontal",
    "bars": [
      { "bar_number": 1, "x": 10.0 },
      { "bar_number": 2, "x": 200.0 }
    ],
    "score_end_x": 400.0
  },
  "marks": [
    { "bar_number": 1, "name": "A" }
  ],
  "tracks": [
    {
      "id": "soprano",
      "name": "Soprano",
      "role": "vocal",
      "variants": [
        { "speed": 1.0, "file": "audio/soprano.ogg" },
        { "speed": 0.8, "file": "audio/soprano_80.ogg" },
        { "speed": 0.6, "file": "audio/soprano_60.ogg" }
      ]
    }
  ]
}
```

### Fields and timing

- `format` must be `"four-vocals-song"`; `version` must be the integer `1`.
  Readers must report unsupported versions rather than guess their meaning.
- `song_version` is an optional nonempty string identifying the song package's content
  revision, typically `"1.0.0"`. It is independent of the integer file-format
  `version`. The library displays it on the song card. Older packages without
  this field are treated as `"1.0.0"`.
- `title` is a nonempty display string.
- `timing.bpm` is a finite positive number in quarter-note beats per minute
  at normal speed. Version 1 uses constant tempo.
- `timing.beats_per_bar` is a positive integer in quarter-note beats.
  Version 1 uses a fixed bar duration. This field is not a time-signature
  denominator. Variable-length bars and tempo maps are outside version 1.
- `score.file` identifies a self-contained SVG with a zero-origin `viewBox`
  and positive width/height. It must not depend on external files or URLs.
- `score.layout` is `"horizontal"`: a single horizontally laid-out system.
- `score.bars` is a nonempty array in playback order. Each `bar_number` is
  a unique integer display label; it does not determine time. Each `x` is a
  finite, nonnegative SVG viewBox coordinate. Coordinates strictly increase.
- `score.score_end_x` is the final closing barline coordinate. It must be
  greater than the last bar's `x` and no greater than the viewBox width.
  Earlier bars end at the next bar's `x`. The closing boundary is not a bar.
- `marks` is an optional array, defaulting to empty. Each mark has a nonempty
  `name` and references an existing `bar_number`. Names may repeat.
- `tracks` is a nonempty array. Track IDs are unique nonempty strings;
  `name` is a nonempty display string. `role` is `vocal`, `backing`, or
  `reference`. The initial package uses `soprano`, `alt`, `tenor`, `bass`,
  `backing_track`, and `original_voices` IDs, preserving the existing app's
  track names. The format does not require all six tracks.
- Each track has a nonempty `variants` array. Every variant references an
  OGG Vorbis file and has a finite positive `speed` multiplier. Speeds must
  be unique within a track and include `1.0`. Slower variants are optional;
  a player should offer a speed only when all selected tracks provide it.

All fields above are required unless explicitly marked optional. JSON numbers
must be finite. Readers may ignore unknown informational fields, but a change
to playback semantics requires a new format version.

For zero-based bar index `i`, its start time in a variant is:

```text
seconds = i × beats_per_bar × 60 / (bpm × speed)
```

Audio files use their own time zero directly. There are **no per-track start
positions or audio offsets**: no `start_beat`, `offset_seconds`, or legacy
`*_start_position` fields. A package requiring such a correction cannot be
represented faithfully in version 1 without preparing aligned source assets.

Audio plays as recorded. Rests or empty bars in the score never mute audio.
Tracks may have different durations, and speed variants may have small
encoding-related length differences. The score endpoint controls cursor
placement, not audio trimming or muting. After the score ends, the cursor
stays at its final endpoint while remaining audio can finish naturally.

## Creating a package from the existing song layout

```sh
python3 scripts/pack_fvsong.py songs/001 songs/love-is-just-around-the-corner.fvsong
```

The packer uses `score.json` for title, song_version, tempo, meter, bars, and marks. It
discovers the six existing track names and their normal, `_120`, `_80`, and `_60`
OGG variants. Absent tracks and optional variants are omitted; a speed variant
without its normal-speed file is rejected. It drops known zero-valued legacy
offset metadata and rejects nonzero or invalid legacy start positions.

The packer checks metadata, SVG dimensions, file availability, and OGG
container signatures. It does not decode audio, verify audible alignment,
or audit SVG content for external dependencies. Authors must supply valid,
self-contained SVG and OGG Vorbis assets. The legacy `songs/song.gd` runtime
configuration is not read by the packer; any nonzero code-only audio offset
must be resolved before packaging.

Existing output files are preserved unless `--overwrite` is passed. The
archive is built in a temporary file and published only after completion.
Set `song_version` in `score.json` before rebuilding a revised song package.
If omitted, the packer writes `"song_version": "1.0.0"` into the manifest.

## Current application support

The app starts in a song-selection menu with Love Is Just Around Corner and
Snowfall included.
Users can import packages from disk, then open them in the player. Imported
archives are copied to `user://songs/` under their SHA-256 digest; identical
packages reuse the existing entry. The player reads the SVG and OGG data
directly from the ZIP. Original source files are not changed.

The player supports optional/custom track IDs and offers speeds common to
all tracks. It reports unsupported versions, missing/invalid assets, and
invalid timing or coordinate metadata before accepting an import.

Runtime limits are 512 MiB for the archive and total uncompressed contents,
128 MiB per member, 1 MiB for the manifest/ZIP directory, and 512 ZIP entries.
ZIP64, encrypted, and multi-volume archives are unsupported. SVG rendering
is bounded to a maximum dimension of 16,384 pixels and 32 megapixels.

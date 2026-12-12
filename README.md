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

The app opens `source/view/menu/menu.tscn`, the song library. Tap a song card
to open it directly; swipe the list to browse more songs. On phones the library
is portrait, with 70-unit song cards and a 44-unit import button. The player
switches to landscape. Android Back returns to the portrait menu and stops
playback. The Android player omits the title/menu header; the desktop player
keeps its song title and **Song library** button.
The app version appears below **FOUR VOCALS**. Each song card displays the
package's `song_version`; older unversioned packages display `v1.0.0`.

Hold a song card for 0.6 seconds to turn it red and reveal **Delete song**.
Scrolling cancels the hold. Tap the red card again, or use Android Back, to
cancel deletion. Deleting an imported song removes only its private library
copy. Deleting an included song hides only that song; importing its package
restores it.

The library uses the player's retro hardware/LCD style, with a green LED
scanner sweeping back and forth in the header.
The five color buttons select one screen color shared by the library and every
song. The choice is saved in `user://settings.cfg` and restored on restart.
Library text and the color picker compensate for the portrait viewport scale.
The picker matches its rendered size in the player; library song names use
larger text for readability, while song cards retain comfortable tap areas.
Both screens use the same LCD shader, with a 4-pixel grid measured in display
pixels. On Android the library frame fills the display; cutout and navigation
insets are applied inside the frame to keep the controls accessible.

**IMPORT** opens a file picker for `.fvsong` packages. Valid songs
are copied into the app's `user://songs/` directory and remain available after
restart; identical packages are not added twice. **Love Is Just Around Corner**
and **Snowfall** are both included and available on a fresh install. Known
identical older imports are shown only once as included songs; different song
versions remain separate. Import errors appear in the menu.
The native file picker is used where supported, with Godot's picker as fallback.
Included packages are cached in `user://song_cache/` before opening, avoiding
repeated ZIP seeks inside the Android APK. Song titles are cached during the
session so returning to the portrait library does not reread every archive.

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

`score.json` contains `song_version` (a string, default `"1.0.0"`), `tempo`,
`beats_per_bar` (a positive integer), `bars`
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

## Single-file song packages

The first `.fvsong` version is defined in [docs/fvsong-v1.md](docs/fvsong-v1.md).
It is a ZIP containing a versioned JSON manifest, an SVG score, and OGG tracks,
with no audio offset fields. Both bundled packages use song version `1.0.0`:

- `songs/love-is-just-around-the-corner.fvsong`: 70 bars, six tracks, 100/80/60% speeds.
- `songs/snowfall.fvsong`: 82 bars at 80 BPM, six tracks, 120/100/80/60% speeds,
  and rehearsal marks A–G.

The packer also includes optional `*_120.ogg` files when present, for 120%
playback. These can be generated with FFmpeg's `atempo=1.2` filter; pitch is
preserved. The player displays the speeds provided by each package.

Build the first package from its unpacked assets with:

```sh
python3 scripts/pack_fvsong.py songs/001 songs/love-is-just-around-the-corner.fvsong
```

Use `--overwrite` to regenerate an existing package. The menu and player load
the package's SVG and OGG assets at runtime, without extracting files beside
the application or requiring Godot import files. Imported track names and
roles determine the player controls; absent tracks are hidden. The speed
button offers speeds shared by all tracks, so changing a voice selection
does not interrupt the available-speed list. A one-speed song disables it.
Snowfall's authoring files are maintained separately; its complete playback
package is included here.

## Checks

```sh
godot --headless --path . --editor --quit
godot --headless --path . --quit-after 90
godot --headless --path . --script tests/playback_regressions.gd
godot --headless --path . --script tests/song_library_regressions.gd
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
Keep `*.fvsong` in the preset's include filter: both packages must be inside
the APK as `assets/songs/love-is-just-around-the-corner.fvsong` and
`assets/songs/snowfall.fvsong`.

Generated `.godot/` caches, local export outputs, signing keys, and Python
caches are ignored. Godot recreates its caches on import.

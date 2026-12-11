#!/usr/bin/env python3

import argparse
import json
import re
import sys
from pathlib import Path


BARLINE_PATTERN = re.compile(
    r'<polyline[^>]*class="BarLine"[^>]*'
    r'points="([0-9.]+),([0-9.]+)\s+([0-9.]+),([0-9.]+)"[^>]*'
    r'transform="(?:'
    r"translate\(([-0-9.]+),([-0-9.]+)\)"
    r"|"
    r"matrix\(([-0-9.]+),[-0-9.]+,[-0-9.]+,([-0-9.]+),([-0-9.]+),[-0-9.]+\)"
    r')"',
)


def _compute_x(match: re.Match) -> float:
    """Return the transformed x-position of a matched BarLine element."""
    x1 = float(match.group(1))
    tx = match.group(5)  # translate tx, or None
    if tx is not None:
        return round(x1 + float(tx), 4)
    # matrix(a,b,c,d,e,f) — we have groups: a=7, d=8, e=9
    # Assumes skew is zero (standard MuseScore export).
    a = float(match.group(7))
    e = float(match.group(9))
    return round(x1 * a + e, 4)


def _auto_threshold(sorted_positions: list[float]) -> float:
    """Automatically determine a suitable cluster threshold from the data.

    The median consecutive gap is a typical measure-to-measure distance.
    Double-barline gaps are an order of magnitude smaller.
    Use 15% of the median gap as a safe threshold.
    """
    if len(sorted_positions) < 3:
        return 50.0
    gaps = sorted(sorted_positions[i + 1] - sorted_positions[i] for i in range(len(sorted_positions) - 1))
    median_gap = gaps[len(gaps) // 2]
    return max(5.0, round(median_gap * 0.15, 1))


def extract_bar_x_positions(
    svg_text: str,
    cluster_threshold: float | None = None,
) -> list[float]:
    seen_positions: set[float] = set()

    for match in BARLINE_PATTERN.finditer(svg_text):
        x_position = _compute_x(match)
        seen_positions.add(x_position)

    sorted_positions = sorted(seen_positions)

    if cluster_threshold is None:
        cluster_threshold = _auto_threshold(sorted_positions)

    # Cluster nearby x-positions (double barlines, final barlines, repeats)
    # within cluster_threshold units belong to the same measure boundary.
    clustered: list[float] = []
    for pos in sorted_positions:
        if not clustered or pos - clustered[-1] > cluster_threshold:
            clustered.append(pos)

    return clustered


def build_output(x_positions: list[float]) -> dict:
    if len(x_positions) < 2:
        return {"bars": []}
    bars = []

    for index, x_position in enumerate(x_positions[:-1], start=1):
        bars.append(
            {
                "bar_number": index,
                "x": x_position,
            }
        )

    return {"bars": bars, "score_end_x": x_positions[-1]}


def main() -> int:
    parser = argparse.ArgumentParser(description="Extract bar intervals between consecutive boundaries in a single-system music-sheet SVG.")
    parser.add_argument("svg", help="Input SVG file")
    parser.add_argument(
        "-o",
        "--output",
        help="Optional output JSON file. Defaults to stdout.",
    )
    parser.add_argument(
        "--cluster-threshold",
        type=float,
        default=None,
        help="Override auto-detected cluster threshold (default: auto). Increase for heavily scaled SVGs.",
    )

    args = parser.parse_args()
    svg_path = Path(args.svg)

    if svg_path.exists():
        if svg_path.is_file():
            svg_text = svg_path.read_text(encoding="utf-8")
            x_positions = extract_bar_x_positions(svg_text, cluster_threshold=args.cluster_threshold)

            if len(x_positions) >= 2:
                output_data = build_output(x_positions)
                output_json = json.dumps(output_data, indent=2)

                if args.output:
                    output_path = Path(args.output)
                    output_path.write_text(output_json + "\n", encoding="utf-8")
                else:
                    print(output_json)

                return 0
            else:
                print("At least two distinct barline boundaries are required in the SVG.", file=sys.stderr)
                return 1
        else:
            print(f"Input path is not a file: {svg_path}", file=sys.stderr)
            return 1
    else:
        print(f"Input SVG not found: {svg_path}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())

#!/usr/bin/env python3

import argparse
import json
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


NUMBER_PATTERN = re.compile(r"[-+]?(?:\d*\.\d+|\d+\.?\d*)(?:[eE][-+]?\d+)?")
TRANSFORM_PATTERN = re.compile(r"([A-Za-z]+)\s*\(([^)]*)\)")


def _transform_point(x: float, y: float, transform: str) -> tuple[float, float]:
    """Apply an SVG transform list, rightmost operation first."""
    if TRANSFORM_PATTERN.sub("", transform).strip(" ,\t\r\n"):
        raise ValueError(f"Invalid SVG transform: {transform}")
    for match in reversed(list(TRANSFORM_PATTERN.finditer(transform))):
        name, arguments = match.groups()
        values = [float(value) for value in NUMBER_PATTERN.findall(arguments)]
        if NUMBER_PATTERN.sub("", arguments).strip(" ,\t\r\n"):
            raise ValueError(f"Invalid transform arguments: {arguments}")
        if name == "translate" and len(values) in (1, 2):
            x += values[0]
            y += values[1] if len(values) == 2 else 0
        elif name == "scale" and len(values) in (1, 2):
            x *= values[0]
            y *= values[-1]
        elif name == "matrix" and len(values) == 6:
            a, b, c, d, e, f = values
            x, y = a * x + c * y + e, b * x + d * y + f
        else:
            raise ValueError(f"Unsupported barline transform: {match.group(0)}")
    if not math.isfinite(x) or not math.isfinite(y):
        raise ValueError("Barline coordinates must be finite")
    return x, y


def _barline_positions(svg_text: str) -> set[float]:
    root = ET.fromstring(svg_text)
    parents = {child: parent for parent in root.iter() for child in parent}
    positions = set()
    for element in root.iter():
        if "BarLine" not in element.attrib.get("class", "").split():
            continue
        tag = element.tag.rsplit("}", 1)[-1]
        if tag == "polyline":
            values = [float(value) for value in NUMBER_PATTERN.findall(element.attrib.get("points", ""))]
            if len(values) != 4:
                raise ValueError("Expected two endpoints for each BarLine polyline")
            x1, y1, x2, y2 = values
        elif tag == "line":
            x1, y1, x2, y2 = (float(element.attrib.get(key, "0")) for key in ("x1", "y1", "x2", "y2"))
        else:
            raise ValueError(f"Unsupported BarLine element: {tag}")
        ancestor = element
        while ancestor is not None:
            transform = ancestor.attrib.get("transform", "")
            x1, y1 = _transform_point(x1, y1, transform)
            x2, y2 = _transform_point(x2, y2, transform)
            ancestor = parents.get(ancestor)
        if not math.isclose(x1, x2, abs_tol=0.0001):
            raise ValueError("Barlines must be vertical in a horizontal score")
        positions.add(round(x1, 4))
    return positions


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
    sorted_positions = sorted(_barline_positions(svg_text))

    if cluster_threshold is None:
        cluster_threshold = _auto_threshold(sorted_positions)
    if not math.isfinite(cluster_threshold) or cluster_threshold < 0:
        raise ValueError("Cluster threshold must be a finite nonnegative number")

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
            try:
                x_positions = extract_bar_x_positions(svg_text, cluster_threshold=args.cluster_threshold)
            except (ValueError, ET.ParseError) as error:
                print(f"Cannot extract barlines: {error}", file=sys.stderr)
                return 1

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

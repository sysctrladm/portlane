#!/usr/bin/env python3
"""Convert the pinned upstream Lucide SVGs to native Swift centerline paths.

No local redraw, per-icon normalization or runtime SVG parser is used. The
build consumes only the mapped SVG files and the upstream license. SVG arc
commands are converted to cubic Beziers by fontTools on the original grid.
"""
import argparse
import hashlib
import json
import math
from pathlib import Path
import re
import tarfile
import xml.etree.ElementTree as ET

from fontTools.pens.recordingPen import RecordingPen
from fontTools.svgLib.path import parse_path
from fontTools.svgLib.path.shapes import PathBuilder

VERSION = "0.468.0"
ROOT = Path(__file__).resolve().parents[1]
MAPPING_FILE = ROOT / "Sources/PortlaneCore/CreationMenuGlyph.swift"
OUTPUT = ROOT / "Sources/Portlane/LucideArtwork.generated.swift"
LICENSE = ROOT / "Resources/InterfaceIcons-LICENSE.txt"


def mapping():
    pairs = re.findall(r'case \.(\w+): return "([a-z0-9-]+)"', MAPPING_FILE.read_text())
    names = [name for _, name in pairs]
    if len(pairs) != 42 or len(set(names)) != len(pairs) or len({key for key, _ in pairs}) != len(pairs):
        raise ValueError("Incomplete or duplicate interface glyph mapping")
    return pairs


def tag(element):
    return element.tag.rsplit('}', 1)[-1]


def svg_commands(data):
    root = ET.fromstring(data)
    expected = {"viewBox": "0 0 24 24", "fill": "none", "stroke": "currentColor",
                "stroke-width": "2", "stroke-linecap": "round", "stroke-linejoin": "round"}
    if tag(root) != "svg" or any(root.get(key) != value for key, value in expected.items()):
        raise ValueError(f"Unexpected SVG design parameters: {root.attrib}")
    result = []
    for element in root:
        kind = tag(element)
        if kind not in {"path", "circle", "ellipse", "rect", "line", "polyline", "polygon"}:
            raise ValueError(f"Unsupported SVG element: {kind}")
        # Do not silently ignore transformations, style overrides or nested artwork.
        if len(element) or any(key in element.attrib for key in ("transform", "style", "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "opacity")):
            raise ValueError(f"Unexpected SVG attributes: {element.attrib}")
        builder = PathBuilder()
        if not builder.add_path_from_element(element) or len(builder.paths) != 1:
            raise ValueError(f"No geometry for {kind}")
        d = builder.paths[0]
        if kind in {"circle", "ellipse"}:
            d += " Z"
        pen = RecordingPen()
        parse_path(d, pen)
        operations = {"moveTo": ("move", 1), "lineTo": ("line", 1), "qCurveTo": ("quad", 2),
                      "curveTo": ("cubic", 3), "closePath": ("close", 0)}
        for op, points in pen.value:
            if op == "endPath":
                continue  # open subpaths must remain open to preserve rounded caps
            if op not in operations or len(points) != operations[op][1]:
                raise ValueError(f"Unsupported pen command: {op} {points}")
            if any(not math.isfinite(n) or not -0.01 <= n <= 24.01 for pt in points for n in pt):
                raise ValueError(f"Invalid centerline coordinates: {points}")
            result.append((operations[op][0], points))
    if not result or result[0][0] != "move" or len(result) < 2:
        raise ValueError("Empty SVG artwork")
    return result


def number(n):
    return f"{n:.8f}".rstrip("0").rstrip(".") if abs(n) >= 1e-8 else "0"


def swift_point(pt):
    return f"CGPoint(x: {number(pt[0])}, y: {number(pt[1])})"


def emit(icons):
    lines = [f"// Generated from lucide-static@{VERSION}; do not edit.",
             "// Source: https://github.com/lucide-icons/lucide — ISC / Feather MIT.",
             "// Original 24-unit centerlines; stroke and scaling are applied by the native renderer.",
             "import Foundation", "import PortlaneCore", "", "enum LucideArtwork {",
             "    static func commands(for glyph: InterfaceGlyph) -> [InterfaceGlyph.Command] {",
             "        switch glyph {"]
    for key, name, data in icons:
        try:
            commands = svg_commands(data)
        except Exception as exc:
            raise ValueError(f"{name}.svg: {exc}") from exc
        lines.append(f"        case .{key}: return [ // {name}; SHA256 {hashlib.sha256(data).hexdigest()}")
        for op, points in commands:
            lines.append(f"            .{op}" + ("(" + ", ".join(map(swift_point, points)) + ")" if points else "") + ",")
        lines.append("        ]")
    lines.extend(["        }", "    }", "}", ""])
    return "\n".join(lines)


def read_member(archive, path):
    member = archive.getmember(path)
    if not member.isfile() or member.size > 2_000_000:
        raise ValueError(f"Invalid package member: {path}")
    with archive.extractfile(member) as content:
        return content.read()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path, help="Official npm pack lucide-static@0.468.0 tarball")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--license", type=Path, default=LICENSE)
    args = parser.parse_args()
    with tarfile.open(args.archive, "r:gz") as archive:
        metadata = json.loads(read_member(archive, "package/package.json"))
        if metadata.get("name") != "lucide-static" or metadata.get("version") != VERSION:
            raise ValueError("Incorrect upstream Lucide package/version")
        icons = [(key, name, read_member(archive, f"package/icons/{name}.svg")) for key, name in mapping()]
        license = read_member(archive, "package/LICENSE").decode("utf-8")
        if "ISC" not in license or "MIT" not in license:
            raise ValueError("Upstream ISC/Feather MIT attribution missing")
    output = emit(icons)
    attribution = (f"Portlane interface artwork — lucide-static@{VERSION}\n"
                   "Source: https://github.com/lucide-icons/lucide\n"
                   "SVG centerlines converted to Swift native paths; uniformly scaled for display.\n"
                   f"Input tarball SHA-256: {hashlib.sha256(args.archive.read_bytes()).hexdigest()}\n\n"
                   + license)
    for path, text in [(args.output, output), (args.license, attribution)]:
        temporary = path.with_suffix(path.suffix + ".tmp")
        temporary.write_text(text, encoding="utf-8")
        temporary.replace(path)
    print(f"Generated {len(icons)} original Lucide glyphs and upstream license ({VERSION}).")


if __name__ == "__main__":
    main()

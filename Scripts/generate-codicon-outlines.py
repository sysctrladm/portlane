#!/usr/bin/env python3
"""Regenerate the bundled Codicon Swift outlines from the pinned input font.
Run only for icon maintenance, not during the normal build.
Requires fontTools. Obtain the input from the matching upstream distribution.
"""
import argparse
import hashlib
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.pens.basePen import BasePen

EXPECTED_SHA256 = "0f1d5219934e96e83b8db162d60b4d8c09b5de1e7d38031cbafe4a3c0f2889c9"
MAPPING = {'terminal': 'terminal', 'server': 'server', 'folder': 'folder', 'folderOpen': 'folder-opened', 'folderPlus': 'new-folder', 'plus': 'add', 'sort': 'sort-precedence', 'sidebar': 'layout-sidebar-left', 'split': 'split-horizontal', 'splitDown': 'split-vertical', 'settings': 'gear', 'serial': 'circuit-board', 'file': 'file', 'fileText': 'note', 'fileUp': 'go-to-file', 'refresh': 'refresh', 'reset': 'discard', 'arrowUp': 'arrow-up', 'external': 'link-external', 'swap': 'arrow-swap', 'close': 'close', 'closeCircle': 'error', 'checkCircle': 'pass', 'info': 'info', 'eye': 'eye', 'eyeOff': 'eye-closed', 'pencil': 'edit', 'trash': 'trash', 'shield': 'shield', 'warningShield': 'workspace-untrusted', 'lock': 'lock', 'unlock': 'unlock', 'paintbrush': 'paintcan', 'network': 'type-hierarchy', 'keyboard': 'record-keys', 'bug': 'bug', 'chevronUp': 'chevron-up', 'chevronDown': 'chevron-down', 'chevronLeft': 'chevron-left', 'chevronRight': 'chevron-right', 'check': 'check', 'closePane': 'close-all'}

class Capture(BasePen):
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.ops = []
    def _moveTo(self, p): self.ops.append(("move", [p]))
    def _lineTo(self, p): self.ops.append(("line", [p]))
    def _qCurveToOne(self, p, q): self.ops.append(("quad", [p, q]))
    def _curveToOne(self, p, q, r): self.ops.append(("cubic", [p, q, r]))
    def _closePath(self): self.ops.append(("close", []))
    def _endPath(self): raise ValueError("Unexpected open contour")

def swift_num(n):
    return f"{n:.6f}".rstrip("0").rstrip(".") or "0"

def swift_pt(p):
    return f"CGPoint(x: {swift_num(p[0]*16/300)}, y: {swift_num((300-p[1])*16/300)})"

def generate_outlines(gs, mapping):
    out = """// Generated from Microsoft Codicons, font internal version 1.11.
// CC BY 4.0: https://github.com/microsoft/vscode-codicons
// Original 300-unit em mapped to 16 points, Y axis inverted. No per-glyph scaling.
// See Scripts/generate-codicon-outlines.py and Resources/InterfaceIcons-LICENSE.txt.
import Foundation

extension InterfaceGlyph {
    public var commands: [Command] {
        switch self {
"""
    for k, v in mapping.items():
        pen = Capture(gs)
        gs[v].draw(pen)
        out += f"        case .{k}: return [ // {v}\n"
        for op, pts in pen.ops:
            out += "            ." + op + ("(" + ", ".join(map(swift_pt, pts)) + ")" if pts else "") + ",\n"
        out += "        ]\n"
    return out + "        }\n    }\n}\n"

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("font", type=Path)
    parser.add_argument("--output", type=Path, default=Path(__file__).resolve().parents[1] / "Sources/PortlaneCore/CodiconOutlines.swift")
    args = parser.parse_args()
    if hashlib.sha256(args.font.read_bytes()).hexdigest() != EXPECTED_SHA256:
        parser.error("Input font does not match the pinned SHA-256.")
    ft = TTFont(args.font)
    if ft["head"].unitsPerEm != 300:
        parser.error("Unexpected design grid.")
    args.output.write_text(generate_outlines(ft.getGlyphSet(), MAPPING), encoding="utf-8")

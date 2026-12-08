#!/usr/bin/env python3
"""Exercise the conversion with synthetic SVG fixtures; real package validation occurs in prepare."""
import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location("generator", Path(__file__).with_name("generate-lucide-artwork.py"))
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)


def svg(inner):
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" '
            'stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
            + inner + '</svg>').encode()


class ConversionTests(unittest.TestCase):
    def test_open_path_stays_open_and_coordinates_are_unscaled(self):
        self.assertEqual(g.svg_commands(svg('<path d="M6 9l6 6 6-6"/>')),
                         [("move", ((6., 9.),)), ("line", ((12., 15.),)), ("line", ((18., 9.),))])

    def test_arcs_and_curves(self):
        commands = g.svg_commands(svg('<path d="M3 5a2 2 0 0 1 2-2h10q1 0 2 1z"/>'))
        self.assertIn("cubic", [cmd for cmd, _ in commands])
        self.assertIn("quad", [cmd for cmd, _ in commands])
        self.assertEqual(commands[-1][0], "close")

    def test_shape_primitives_and_separate_subpaths(self):
        for element in ['<circle cx="12" cy="12" r="8"/>', '<ellipse cx="12" cy="12" rx="8" ry="6"/>',
                        '<rect x="3" y="4" width="18" height="16" rx="2"/>', '<polygon points="3 3 21 3 12 21"/>']:
            self.assertEqual(g.svg_commands(svg(element))[-1][0], "close")
        commands = g.svg_commands(svg('<line x1="3" y1="3" x2="21" y2="21"/><polyline points="6 9 12 15 18 9"/>'))
        self.assertEqual(sum(cmd == "move" for cmd, _ in commands), 2)
        self.assertNotIn("close", [cmd for cmd, _ in commands])

    def test_fail_closed_on_unexpected_art(self):
        for bad in ['<g><path d="M3 3h6"/></g>', '<path transform="translate(1 1)" d="M3 3h6"/>',
                    '<path stroke="red" d="M3 3h6"/>', '<path d="M-8 3h6"/>']:
            with self.assertRaises(ValueError):
                g.svg_commands(svg(bad))
        with self.assertRaises(ValueError):
            g.svg_commands(svg('<path d="M3 3h6"/>').replace(b'stroke-width="2"', b'stroke-width="3"'))

    def test_mapping_and_deterministic_generation(self):
        pairs = g.mapping()
        self.assertEqual(len(pairs), 42)
        self.assertEqual(dict(pairs)['folderOpen'], 'folder-open')
        sample = [(key, name, svg('<path d="M3 3h6"/>')) for key, name in pairs]
        result = g.emit(sample)
        self.assertEqual(result, g.emit(sample))
        self.assertEqual(result.count('case .'), 42)
        self.assertIn('CGPoint(x: 3, y: 3)', result)


if __name__ == '__main__':
    unittest.main()

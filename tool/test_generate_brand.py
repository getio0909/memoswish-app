"""品牌转换器的拒绝路径与平台映射回归。"""

import json
import unittest
from generate_brand import ROOT, generate, load_master


class BrandGenerationTest(unittest.TestCase):
    def setUp(self):
        self.source = (ROOT / 'assets/brand/master.svg').read_bytes()

    def test_reject_wrong_canvas(self):
        with self.assertRaisesRegex(ValueError, '108 dp'):
            load_master(self.source.replace(b'0 0 108 108', b'0 0 100 100'))

    def test_reject_missing_monochrome_layer(self):
        with self.assertRaisesRegex(ValueError, 'Missing master layer: monochrome'):
            load_master(self.source.replace(b'id="monochrome"', b'id="other"'))

    def test_reject_unhandled_transform_instead_of_silently_drifting(self):
        with self.assertRaisesRegex(ValueError, 'Unsupported master transform'):
            load_master(self.source.replace(b'scale(0.709)', b'rotate(90)'))

    def test_reject_unhandled_path_attribute(self):
        source = self.source.replace(b'stroke-width="9.4"', b'stroke-width="9.4" opacity="0.5"')
        with self.assertRaisesRegex(ValueError, 'Unsupported SVG attribute: opacity'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_reject_layer_opacity_instead_of_different_vector_and_raster(self):
        source = self.source.replace(b'id="foreground"', b'id="foreground" opacity="0.5"')
        with self.assertRaisesRegex(ValueError, 'Unsupported mark layer'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_reject_object_bounding_box_gradient(self):
        gradient = b'<defs><linearGradient id="g" gradientUnits="objectBoundingBox"/></defs></svg>'
        source = self.source.replace(b'</svg>', gradient)
        with self.assertRaisesRegex(ValueError, 'user-space linear gradients'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_reject_transparent_background(self):
        source = self.source.replace(b'fill="#FFDCDD"', b'fill="#FFDCDD00"')
        with self.assertRaisesRegex(ValueError, 'opaque RGB'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_reject_hidden_foreground(self):
        source = self.source.replace(b'id="foreground"', b'id="foreground" display="none"')
        with self.assertRaisesRegex(ValueError, 'Unsupported layer display'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_reject_unmapped_master_layer(self):
        source = self.source.replace(b'</svg>', b'<g id="extra"/></svg>')
        with self.assertRaisesRegex(ValueError, 'Unsupported or duplicate master layer'):
            generate(source, lambda svg, size: b'fake PNG')

    def test_small_bitmaps_use_the_simplified_mark(self):
        used = {}
        generate(self.source, lambda svg, size: used.setdefault((size, 'id="small"' in svg), b'fake PNG'))
        self.assertTrue(all(small == (size <= 32) for size, small in used))
        self.assertIn((16, True), used)
        self.assertIn((48, False), used)

    def test_legacy_launch_window_stays_dark(self):
        outputs = generate(self.source, lambda svg, size: b'fake PNG')
        res = 'android/app/src/main/res'
        self.assertIn(b'"brand_launch">#0B0A0E<', outputs[f'{res}/values/brand_colors.xml'])
        self.assertIn(b'@color/brand_launch', outputs[f'{res}/drawable/launch_background.xml'])

    def test_manifest_binds_source_and_platform_outputs(self):
        calls = []
        def render(svg, size):
            calls.append((svg, size))
            return f'PNG:{size}:{svg}'.encode()
        outputs = generate(self.source, render)
        manifest = json.loads(outputs['assets/brand/generated.json'])
        self.assertEqual(set(manifest['outputs']), set(outputs) - {'assets/brand/generated.json'})
        self.assertEqual(len(calls), len(set(calls)))
        self.assertIn('android/app/src/main/res/mipmap-anydpi-v33/ic_launcher.xml', outputs)
        self.assertIn('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png', outputs)
        self.assertFalse(any('commercial' in name.lower() for name in outputs))
        self.assertEqual(outputs['lib/assets/brand/icon.png'], outputs['assets/brand/icon.png'])
        self.assertEqual(outputs, generate(self.source, lambda svg, size: f'PNG:{size}:{svg}'.encode()))


if __name__ == '__main__':
    unittest.main()

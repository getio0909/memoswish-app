"""从唯一 SVG 母版生成平台资产；仅使用标准库和固定版本 Inkscape。"""

import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
SVG = 'http://www.w3.org/2000/svg'
ANDROID = 'http://schemas.android.com/apk/res/android'
ET.register_namespace('', SVG)
MARKS = ('foreground', 'small', 'monochrome')
# 自适应图标由系统裁到中央 72 单位；其余平台的位图直接按同一范围导出，小图再略微收紧。
VIEWS = {'icon': '18 18 72 72', 'small': '20 20 68 68'}
SMALL_MAX = 32
# Android 11 及更早版本的启动窗口保持深色，与图标底色无关。
LEGACY_LAUNCH = '#0B0A0E'


def digest(data):
    return hashlib.sha256(data).hexdigest()


def load_master(source):
    root = ET.fromstring(source)
    if root.tag != f'{{{SVG}}}svg' or root.attrib.get('viewBox') != '0 0 108 108':
        raise ValueError('Master must use the 108 dp canvas')
    if set(root.attrib) - {'viewBox', 'width', 'height'}:
        raise ValueError('Unsupported master attribute')
    defs = root.findall(f'{{{SVG}}}defs')
    layers = {node.attrib.get('id'): node for node in root if node not in defs}
    for key in (*MARKS, 'background'):
        if key not in layers:
            raise ValueError(f'Missing master layer: {key}')
    if len(defs) > 1 or len(root) != 4 + len(defs) or set(layers) != {'background', *MARKS}:
        raise ValueError('Unsupported or duplicate master layer')
    for key in MARKS:
        layer = layers[key]
        if layer.tag != f'{{{SVG}}}g' or set(layer.attrib) - {'id', 'transform', 'display'}:
            raise ValueError('Unsupported mark layer attribute or element')
        expected_display = None if key == 'foreground' else 'none'
        if layer.attrib.get('display') != expected_display:
            raise ValueError('Unsupported layer display')
        if not re.fullmatch(
            r'translate\([\d.]+ [\d.]+\) scale\([\d.]+\)', layer.attrib.get('transform', '')
        ):
            raise ValueError('Unsupported master transform')
    background = layers['background']
    if (
        background.tag != f'{{{SVG}}}rect'
        or background.attrib != {
            'id': 'background', 'width': '108', 'height': '108', 'fill': background.get('fill'),
        }
    ):
        raise ValueError('Background must be an untransformed full-canvas rectangle')
    if not re.fullmatch(r'#[0-9A-Fa-f]{6}', background.get('fill', '')):
        raise ValueError('Background must be an opaque RGB color')
    return root, layers


def variant(root, kind):
    result = copy.deepcopy(root)
    if kind in VIEWS:
        result.set('viewBox', VIEWS[kind])
    mark = 'foreground' if kind == 'icon' else kind
    for node in list(result):
        key = node.attrib.get('id')
        if key in MARKS and key != mark:
            result.remove(node)
        elif key == 'background' and kind not in VIEWS:
            result.remove(node)
        elif key == mark:
            node.attrib.pop('display', None)
    return ET.tostring(result, encoding='unicode')


def vector(root, layers, kind, size=108):
    ET.register_namespace('android', ANDROID)
    ET.register_namespace('aapt', 'http://schemas.android.com/aapt')
    def attr(key):
        return f'{{{ANDROID}}}{key}'

    result = ET.Element('vector', {
        attr('width'): f'{size}dp', attr('height'): f'{size}dp',
        attr('viewportWidth'): '108', attr('viewportHeight'): '108',
    })
    layer = layers[kind]
    tx, ty, scale = re.findall(r'[\d.]+', layer.attrib['transform'])
    group = ET.SubElement(result, 'group', {
        attr('translateX'): tx, attr('translateY'): ty,
        attr('scaleX'): scale, attr('scaleY'): scale,
    })
    gradients = {item.attrib['id']: item for item in root.iterfind(f'{{{SVG}}}defs/*')}
    for gradient in gradients.values():
        if (
            gradient.tag != f'{{{SVG}}}linearGradient'
            or gradient.get('gradientUnits') != 'userSpaceOnUse'
            or set(gradient.attrib) != {'id', 'gradientUnits', 'x1', 'y1', 'x2', 'y2'}
            or any(stop.tag != f'{{{SVG}}}stop' or set(stop.attrib) != {'offset', 'stop-color'} for stop in gradient)
        ):
            raise ValueError('Only explicit user-space linear gradients are supported')
    for path in layer:
        if path.tag != f'{{{SVG}}}path':
            raise ValueError('Only SVG paths are supported in mark layers')
        node = ET.SubElement(group, 'path', {attr('pathData'): path.attrib['d']})
        names = {
            'fill': 'fillColor', 'stroke': 'strokeColor', 'stroke-width': 'strokeWidth',
            'stroke-linejoin': 'strokeLineJoin', 'stroke-linecap': 'strokeLineCap',
            'fill-opacity': 'fillAlpha', 'fill-rule': 'fillType',
        }
        for key, value in path.attrib.items():
            if key == 'd':
                continue
            if key not in names:
                raise ValueError(f'Unsupported SVG attribute: {key}')
            name = names[key]
            if value.startswith('url(#'):
                gradient = gradients[value[5:-1]]
                aapt = ET.SubElement(
                    node, '{http://schemas.android.com/aapt}attr', {'name': f'android:{name}'}
                )
                out = ET.SubElement(aapt, 'gradient', {
                    attr('type'): 'linear', attr('startX'): gradient.attrib['x1'],
                    attr('startY'): gradient.attrib['y1'], attr('endX'): gradient.attrib['x2'],
                    attr('endY'): gradient.attrib['y2'],
                })
                for stop in gradient:
                    ET.SubElement(out, 'item', {
                        attr('offset'): stop.attrib['offset'], attr('color'): stop.attrib['stop-color'],
                    })
            else:
                node.set(attr(name), {'none': '#00000000', 'evenodd': 'evenOdd'}.get(value, value))
    return ET.tostring(result, encoding='unicode') + '\n'


def generate(source, render):
    root, layers = load_master(source)
    outputs = {}

    def put(path, data):
        outputs[path] = data.encode() if isinstance(data, str) else data

    bg = layers['background'].attrib['fill']
    res = 'android/app/src/main/res'
    put(f'{res}/values/brand_colors.xml',
        f'<resources><color name="brand_background">{bg}</color>'
        f'<color name="brand_launch">{LEGACY_LAUNCH}</color></resources>\n')
    for night, surface in [('', '#FFF8FA'), ('-night', '#101018')]:
        put(f'{res}/values{night}/launch_colors.xml',
            f'<resources><color name="launch_surface">{surface}</color></resources>\n')
    for kind in ('foreground', 'monochrome'):
        put(f'{res}/drawable/brand_{kind}.xml', vector(root, layers, kind))
    put(f'{res}/drawable/brand_splash.xml', vector(root, layers, 'foreground', 288))
    for version in (26, 33):
        mono = '<monochrome android:drawable="@drawable/brand_monochrome"/>' if version == 33 else ''
        put(f'{res}/mipmap-anydpi-v{version}/ic_launcher.xml',
            f'<adaptive-icon xmlns:android="{ANDROID}">'
            '<background android:drawable="@color/brand_background"/>'
            '<foreground android:drawable="@drawable/brand_foreground"/>'
            f'{mono}</adaptive-icon>\n')
    launch = (
        f'<layer-list xmlns:android="{ANDROID}">'
        '<item android:drawable="@color/{surface}"/>'
        '<item android:width="288dp" android:height="288dp" android:gravity="center" '
        'android:drawable="@drawable/brand_splash"/></layer-list>\n'
    )
    for directory in ('drawable', 'drawable-v21'):
        put(f'{res}/{directory}/launch_background.xml', launch.replace('{surface}', 'brand_launch'))
    put(f'{res}/drawable-v31/launch_background.xml', launch.replace('{surface}', 'launch_surface'))
    # Android 11 及更早版本由系统在应用读取主题前绘制启动窗口，固定使用深色底色。
    legacy = (
        '<item name="android:windowLightStatusBar">false</item>'
        '<item name="android:windowLightNavigationBar">false</item>'
        '<item name="android:statusBarColor">@color/brand_launch</item>'
        '<item name="android:navigationBarColor">@color/brand_launch</item>'
    )
    for night in ('', '-night'):
        put(f'{res}/values{night}/styles.xml',
            '<resources><style name="LaunchTheme" parent="@android:style/Theme.Black.NoTitleBar">'
            '<item name="android:windowBackground">@drawable/launch_background</item>'
            f'{legacy}</style><style name="NormalTheme" parent="@android:style/Theme.Black.NoTitleBar">'
            f'<item name="android:windowBackground">@color/brand_launch</item>{legacy}'
            '</style></resources>\n')
        parent = 'Theme.Black.NoTitleBar' if night else 'Theme.Light.NoTitleBar'
        light = 'false' if night else 'true'
        bars = (
            f'<item name="android:windowLightStatusBar">{light}</item>'
            f'<item name="android:windowLightNavigationBar">{light}</item>'
            '<item name="android:statusBarColor">@color/launch_surface</item>'
            '<item name="android:navigationBarColor">@color/launch_surface</item>'
        )
        splash = (
            '<item name="android:windowSplashScreenBackground">@color/launch_surface</item>'
            '<item name="android:windowSplashScreenAnimatedIcon">@drawable/brand_splash</item>'
            '<item name="android:windowSplashScreenAnimationDuration">0</item>'
        )
        put(f'{res}/values{night}-v31/styles.xml',
            f'<resources><style name="LaunchTheme" parent="@android:style/{parent}">'
            '<item name="android:windowBackground">@drawable/launch_background</item>'
            f'{bars}{splash}</style><style name="NormalTheme" parent="@android:style/{parent}">'
            f'<item name="android:windowBackground">@color/launch_surface</item>{bars}'
            '</style></resources>\n')
    cache = {}

    def png(kind, size):
        if kind == 'icon' and size <= SMALL_MAX:
            kind = 'small'
        key = kind, size
        if key not in cache:
            cache[key] = render(variant(root, kind), size)
        return cache[key]

    for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
        put(f'{res}/mipmap-{density}/ic_launcher.png', png('icon', size))
    for catalog in (
        'ios/Runner/Assets.xcassets/AppIcon.appiconset',
        'macos/Runner/Assets.xcassets/AppIcon.appiconset',
    ):
        contents = json.loads((ROOT / catalog / 'Contents.json').read_text())
        for image in contents['images']:
            size = round(float(image['size'].split('x')[0]) * float(image.get('scale', '1x')[:-1]))
            put(f"{catalog}/{image['filename']}", png('icon', size))
    put('assets/brand/icon.png', png('icon', 432))
    put('lib/assets/brand/icon.png', png('icon', 432))
    put('assets/brand/mark.png', png('foreground', 432))
    put('assets/brand/monochrome.png', png('monochrome', 432))
    put('linux/runner/resources/app_icon.png', png('icon', 256))
    frames = [(size, png('icon', size)) for size in (16, 32, 48, 64, 128, 256)]
    ico = bytearray(struct.pack('<HHH', 0, 1, len(frames)))
    offset = 6 + 16 * len(frames)
    for size, data in frames:
        ico.extend(struct.pack('<BBBBHHII', size % 256, size % 256, 0, 0, 1, 32, len(data), offset))
        offset += len(data)
    for _, data in frames:
        ico.extend(data)
    put('windows/runner/resources/app_icon.ico', bytes(ico))
    manifest = {
        'master_sha256': digest(source), 'inkscape': '1.4',
        'outputs': {name: digest(data) for name, data in sorted(outputs.items())},
    }
    put('assets/brand/generated.json', json.dumps(manifest, indent=2) + '\n')
    return outputs


def main():
    parser = argparse.ArgumentParser(description='Generate or verify brand assets from master.svg')
    parser.add_argument('--check', action='store_true')
    args = parser.parse_args()
    version = subprocess.run(
        ['inkscape', '--version'], check=True, capture_output=True, text=True
    ).stdout
    if not version.startswith('Inkscape 1.4 '):
        raise RuntimeError('Inkscape 1.4 is required for byte-identical generation')
    with tempfile.TemporaryDirectory(prefix='memoswish-brand-') as directory:
        def render(svg, size):
            source = Path(directory) / 'source.svg'
            output = Path(directory) / 'output.png'
            source.write_text(svg)
            color_mode = 'RGB_8' if 'id="background"' in svg else 'RGBA_8'
            subprocess.run([
                'inkscape', str(source), '--export-area-page',
                f'--export-png-color-mode={color_mode}',
                '--export-png-use-dithering=false', '--export-png-compression=6',
                f'--export-width={size}', f'--export-height={size}',
                f'--export-filename={output}',
            ], check=True, capture_output=True,
                env={**os.environ, 'LC_ALL': 'C', 'SOURCE_DATE_EPOCH': '0'})
            return output.read_bytes()
        outputs = generate((ROOT / 'assets/brand/master.svg').read_bytes(), render)
    stale = []
    for name, data in outputs.items():
        path = ROOT / name
        if args.check:
            if not path.exists() or path.read_bytes() != data:
                stale.append(name)
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
    if stale:
        raise SystemExit('Brand assets differ: ' + ', '.join(stale))
    print('PASS brand assets: ' + ('byte-identical' if args.check else 'generated'))


if __name__ == '__main__':
    main()

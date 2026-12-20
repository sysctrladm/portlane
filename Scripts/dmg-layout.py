#!/usr/bin/env python3
"""Write and verify Finder layout metadata on the actual mounted disk image."""
import argparse
from pathlib import Path
import struct

WINDOW_WIDTH, WINDOW_HEIGHT = 640, 360
# Finder window bounds include its title bar. Reserve 32 pt for chrome
# and at least 12 pt below the scaled footer artwork.
# Finder owns resize/zoom controls; these bounds only set the initial layout.
WINDOW_CHROME_ALLOWANCE = 32
ARTWORK_BOTTOM = 316
MIN_BOTTOM_MARGIN = 12
ICON_SIZE, LABEL_SIZE = 100.0, 12.0
POSITIONS = {'Portlane.app': (160, 163), 'Applications': (480, 163)}
# Finder stores absolute coordinates, not a dynamic screen-center instruction.
# Center on a representative 1440 x 900 logical-point desktop.
REFERENCE_WIDTH, REFERENCE_HEIGHT = 1440, 900


def centered_bounds(width, height):
    x = max(0, (width - WINDOW_WIDTH) // 2)
    y = max(0, (height - WINDOW_HEIGHT) // 2)
    return '{{%d, %d}, {%d, %d}}' % (x, y, WINDOW_WIDTH, WINDOW_HEIGHT)


BOUNDS = centered_bounds(REFERENCE_WIDTH, REFERENCE_HEIGHT)
BACKGROUND = '.background.tiff'


def write_layout(root):
    from ds_store import DSStore
    from mac_alias import Alias
    alias = Alias.for_file(str(root / BACKGROUND)).to_bytes()
    with DSStore.open(str(root / '.DS_Store'), 'w+') as store:
        store['.']['vSrn'] = ('long', 1)
        store['.']['icvl'] = ('type', b'icnv')
        store['.']['bwsp'] = {
            'WindowBounds': BOUNDS, 'ShowToolbar': False,
            'ShowSidebar': False, 'ContainerShowSidebar': False,
            'ShowStatusBar': False, 'ShowPathbar': False,
            'ShowTabView': False, 'PreviewPaneVisibility': False,
            'SidebarWidth': 0,
        }
        store['.']['icvp'] = {
            'viewOptionsVersion': 1, 'backgroundType': 2,
            'backgroundImageAlias': alias,
            'backgroundColorRed': 0.96, 'backgroundColorGreen': 0.96,
            'backgroundColorBlue': 0.96,
            'gridOffsetX': 0.0, 'gridOffsetY': 0.0, 'gridSpacing': 100.0,
            'arrangeBy': 'none', 'showIconPreview': False,
            'showItemInfo': False, 'labelOnBottom': True,
            'textSize': LABEL_SIZE, 'iconSize': ICON_SIZE,
            'scrollPositionX': 0.0, 'scrollPositionY': 0.0,
        }
        for name, position in POSITIONS.items():
            store[name]['Iloc'] = position


def require(condition, description):
    if not condition:
        raise RuntimeError(description)


def verify_layout(root):
    from ds_store import DSStore
    from mac_alias import Alias
    require((root / 'Portlane.app/Contents/MacOS/Portlane').is_file(), 'Missing app')
    link = root / 'Applications'
    require(link.is_symlink() and str(link.readlink()) == '/Applications', 'Invalid Applications shortcut')
    require((root / BACKGROUND).stat().st_size > 0, 'Missing background')
    with DSStore.open(str(root / '.DS_Store'), 'r') as store:
        for name, position in POSITIONS.items():
            require(tuple(store[name]['Iloc']) == position, f'Invalid position: {name}')
        window = store['.']['bwsp']
        require(window['WindowBounds'] == BOUNDS, 'Invalid window bounds')
        for key in ('ShowToolbar', 'ShowSidebar', 'ShowStatusBar', 'ShowPathbar'):
            require(not window[key], f'Unexpected Finder control: {key}')
        view = store['.']['icvp']
        require(view['iconSize'] == ICON_SIZE and view['textSize'] == LABEL_SIZE and view['arrangeBy'] == 'none', 'Invalid icon view settings')
        require(view['backgroundType'] == 2 and bool(view['backgroundImageAlias']), 'Missing background alias')
        Alias.from_bytes(view['backgroundImageAlias'])
    print('Finder layout, app and Applications shortcut verified.')


def verify_assets(root):
    """Validate both source resolutions before assembling the Finder TIFF."""
    for name, scale in [('background.png', 1), ('background@2x.png', 2)]:
        with (root / name).open('rb') as f:
            header = f.read(24)
        require(len(header) == 24 and header[:8] == b'\x89PNG\r\n\x1a\n' and header[12:16] == b'IHDR', f'Invalid PNG: {name}')
        require(struct.unpack('>II', header[16:24]) == (WINDOW_WIDTH * scale, WINDOW_HEIGHT * scale), f'Incorrect background dimensions: {name}')
    require(WINDOW_HEIGHT - WINDOW_CHROME_ALLOWANCE - ARTWORK_BOTTOM >= MIN_BOTTOM_MARGIN,
            'Insufficient visible space below installer footer')
    # Keep real Finder icons and their labels clear of the baked-in header/footer.
    app_x, app_y = POSITIONS['Portlane.app']
    folder_x, folder_y = POSITIONS['Applications']
    require(app_y == folder_y and app_x + folder_x == WINDOW_WIDTH, 'Unbalanced Finder icon positions')
    require(app_x - ICON_SIZE / 2 >= 0 and folder_x + ICON_SIZE / 2 <= WINDOW_WIDTH, 'Icon exceeds window bounds')
    require(app_y - ICON_SIZE / 2 > 84 and app_y + ICON_SIZE / 2 + LABEL_SIZE * 2 < 272, 'Icon or label overlaps header/footer')
    print('Standard and Retina DMG background dimensions and icon spacing verified.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('write', 'verify', 'check-assets'))
    parser.add_argument('volume', type=Path)
    args = parser.parse_args()
    if args.action == 'check-assets':
        verify_assets(args.volume)
    else:
        if args.action == 'write':
            write_layout(args.volume)
        verify_layout(args.volume)

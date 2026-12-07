#!/usr/bin/env python3
"""Write and verify Finder layout metadata on the actual mounted disk image."""
import argparse
from pathlib import Path
from ds_store import DSStore
from mac_alias import Alias

POSITIONS = {'Portlane.app': (150, 145), 'Applications': (450, 145)}
BOUNDS = '{{100, 100}, {600, 320}}'
BACKGROUND = '.background.tiff'


def write_layout(root):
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
            'textSize': 16.0, 'iconSize': 128.0,
            'scrollPositionX': 0.0, 'scrollPositionY': 0.0,
        }
        for name, position in POSITIONS.items():
            store[name]['Iloc'] = position


def require(condition, description):
    if not condition:
        raise RuntimeError(description)


def verify_layout(root):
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
        require(view['iconSize'] == 128.0 and view['arrangeBy'] == 'none', 'Invalid icon view settings')
        require(view['backgroundType'] == 2 and bool(view['backgroundImageAlias']), 'Missing background alias')
        Alias.from_bytes(view['backgroundImageAlias'])
    print('Finder layout, app and Applications shortcut verified.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('write', 'verify'))
    parser.add_argument('volume', type=Path)
    args = parser.parse_args()
    if args.action == 'write':
        write_layout(args.volume)
    verify_layout(args.volume)

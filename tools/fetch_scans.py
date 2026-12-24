"""Populate the offline texture working cache for weathering.py."""
import json
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import Request, urlopen
from PIL import Image

CACHE = Path(__file__).resolve().parents[1] / '.work/textures'
CHANNELS = {
    'painted_concrete': ('diff',),
    'peeling_painted_wall': ('diff', 'disp', 'nor_gl'),
    'dirty_concrete': ('diff', 'disp', 'nor_gl'),
    'concrete_wall_005': ('diff', 'nor_gl'),
    'damaged_concrete_floor_03': ('diff', 'disp', 'nor_gl'),
    'rusty_metal_04': ('diff', 'arm', 'nor_gl'),
    'rusty_metal_05': ('diff', 'nor_gl'),
    'fabric_leather_01': ('nor_gl',),
    'rough_wood': ('diff', 'arm', 'nor_gl'),
}


def download(url):
    request = Request(url, headers={'User-Agent': 'Basement-horror-godot-local-art/1.0'})
    with urlopen(request, timeout=90) as response:
        return response.read()


def fetch(name):
    size = '1k' if name in ('fabric_leather_01','rough_wood') else '2k'
    metadata = None
    for key in CHANNELS[name]:
        path = CACHE / f'{name}_{key}_{size}.jpg'
        if not path.is_file():
            if metadata is None:
                metadata = json.loads(download(f'https://api.polyhaven.com/files/{name}'))
            data = download(metadata[{'diff':'Diffuse','disp':'Displacement'}.get(key,key) if key not in metadata else key][size]['jpg']['url'])
            tmp = path.with_suffix('.tmp')
            tmp.write_bytes(data)
            with Image.open(tmp) as img:
                img.verify()
            tmp.replace(path)
        with Image.open(path) as im:
            assert im.height == im.width == int(size[0])*1024, path
        print(path.name)


if __name__ == '__main__':
    CACHE.mkdir(parents=True, exist_ok=True)
    with ThreadPoolExecutor(max_workers=3) as pool:
        list(pool.map(fetch, CHANNELS))

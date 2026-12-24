"""Copy the original pack's maps unchanged and apply Godot import settings."""
from pathlib import Path
import argparse
import zipfile

BASE=Path(__file__).resolve().parents[1]/'combat/models/fps'


def copy_maps(path):
    BASE.mkdir(parents=True,exist_ok=True)
    with zipfile.ZipFile(path) as a:
        maps=[n for n in a.namelist() if n.startswith('textures/') and n.endswith('.png')]
        if len(maps)!=7:raise ValueError("Expected the Cransh FPS pistol source")
        for key in maps:
            target=BASE/Path(key).name
            payload=a.read(key)
            if not target.is_file() or target.read_bytes()!=payload:
                target.write_bytes(payload)
            meta=target.with_suffix('.png.import')
            if not meta.exists():
                meta.write_text(f"""[remap]
importer="texture"
type="CompressedTexture2D"

[deps]
source_file="res://combat/models/fps/{target.name}"

[params]
compress/mode=2
compress/high_quality=true
compress/normal_map={1 if 'normal' in key else 0}
compress/channel_pack=0
mipmaps/generate=true
roughness/mode=0
process/fix_alpha_border=false
detect_3d/compress_to=0
""")


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    copy_maps(parser.parse_args().archive)


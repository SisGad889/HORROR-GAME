"""Build selected fixture batches. Bake to .res with tools/fixtures/bake.gd."""
from argparse import ArgumentParser
import importlib
import json
from forms import Fixture, SIZE, WORK

FAMILIES = {
    'staff': ('lockers','bench','chair','desk'),
    'stores': ('shelf','cart','files','crates','rack','forms'),
    'clinic': ('gurney','sink','screen','iv'),
    'panel': ('console','radio'),
    'pumps': ('motor','tank')
}


def build():
    parser = ArgumentParser()
    parser.add_argument('--ao',type=int,default=48)
    parser.add_argument('items',nargs='*')
    args=parser.parse_args()
    regions=json.loads((WORK/'regions.json').read_text())
    for item in args.items or SIZE.keys():
        module = next(k for k,v in FAMILIES.items() if item in v)
        kit = Fixture(item,regions)
        getattr(importlib.import_module(module),item)(kit)
        kit.save(args.ao)


if __name__ == '__main__':
    build()

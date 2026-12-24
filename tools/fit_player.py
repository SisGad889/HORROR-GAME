"""Retain the rigid parts and their pivots for the shared FPS rig."""
import argparse
import json
import struct
from copy import deepcopy
from pathlib import Path


def source(path):
    data = path.read_bytes()
    magic, version, length, size, kind = struct.unpack_from('<4s4I', data)
    assert magic == b'glTF' and version == 2 and length == len(data) and kind == 0x4e4f534a, path
    info = json.loads(data[20:20+size])
    size_bin, name = struct.unpack_from('<I4s', data, size+20)
    assert name == b'BIN\0' and size_bin == len(data)-28-size
    return info, data[28+size:]


def save(path, doc, buf):
    def padded(b, pad):
        return b+pad*(-len(b) % 4)
    doc['buffers'] = [{'byteLength': len(buf)}]
    header = padded(json.dumps(doc, separators=(',', ':')).encode(), b' ')
    payload = padded(buf, b'\0')
    size = 28+len(header)+len(payload)
    path.write_bytes(struct.pack('<4sII', b'glTF', 2, size) +
                     struct.pack('<I4s', len(header), b'JSON') + header +
                     struct.pack('<I4s', len(payload), b'BIN\0') + payload)


def rigid_only(template, destination):
    base, rigid = source(template)
    doc = {'asset': {'version': '2.0', 'generator': 'Basement / fit_player'},
           'accessors': [], 'bufferViews': [], 'scene': 0, 'scenes': [{'nodes': []}],
           'nodes': [], 'meshes': []}
    buf = bytearray()

    def transfer(src, binary, slot):
        ref = deepcopy(src['accessors'][slot])
        packet = deepcopy(src['bufferViews'][ref['bufferView']])
        address = packet.get('byteOffset', 0)
        data = binary[address:address+packet['byteLength']]
        assert len(data) == packet['byteLength']
        buf.extend(bytes(-len(buf) % 4))
        packet['byteOffset'] = len(buf)
        buf.extend(data)
        ref['bufferView'] = len(doc['bufferViews'])
        doc['bufferViews'].append(packet)
        doc['accessors'].append(ref)
        return len(doc['accessors'])-1

    for i in base['scenes'][base['scene']]['nodes']:
        node = deepcopy(base['nodes'][i])
        if 'mesh' not in node or 'skin' in node:
            continue
        assert 'children' not in node
        shape = deepcopy(base['meshes'][node['mesh']])
        for prim in shape['primitives']:
            prim.pop('material', None)
            prim['indices'] = transfer(base, rigid, prim['indices'])
            prim['attributes'] = {key: transfer(base, rigid, value)
                                  for key, value in prim['attributes'].items()}
        node['mesh'] = len(doc['meshes'])
        doc['meshes'].append(shape)
        doc['scenes'][0]['nodes'].append(len(doc['nodes']))
        doc['nodes'].append(node)
    if not doc['nodes']:
        raise ValueError(f'No rigid pieces in {template}')
    save(destination, doc, bytes(buf))
    print(destination.name, len(doc['meshes']), 'meshes', len(buf), 'bytes')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='Directory containing Knife.glb and Revolver.glb')
    parser.add_argument('out', type=Path)
    args = parser.parse_args()
    args.out.mkdir(exist_ok=True, parents=True)
    for name in ('Revolver.glb', 'Knife.glb'):
        rigid_only(args.source/name, args.out/name)


if __name__ == '__main__':
    main()

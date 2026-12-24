#!/usr/bin/env python3
"""Local Godot references for graphify query. No semantic guesses or network."""
from collections import defaultdict
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "graphify-out"
roots = ("combat", "creature", "level", "native", "scene", "shaders", "tools", "ui", "tests")
kinds = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".gdextension",
         ".cpp", ".h", ".hpp", ".glsl", ".py", ".godot"}
paths = [ROOT / "project.godot", ROOT / "Main.tscn"]
for directory in roots:
    paths.extend(p for p in (ROOT / directory).rglob("*")
                 if p.suffix in kinds and p.is_file() and not p.is_symlink())
files = {p.relative_to(ROOT).as_posix():p for p in sorted(paths)}
nodes, links = {}, {}
names = defaultdict(list)

def node(uid, label, file, line=1):
    nodes[uid] = dict(id=uid, label=label, file_type="code", source_file=file,
                      source_location=f"L{line}", community=file.split('/')[0])

def edge(a, b, relation, file, line):
    if a == b:
        return
    links.setdefault((a,b),dict(source=a,target=b,relation=relation,
        confidence="EXTRACTED",weight=1.0,source_file=file,source_location=f"L{line}"))

for file, path in files.items():
    node(file,file,file)
    if path.stat().st_size>6_000_000:
        continue
    owner = file
    for i, line in enumerate(path.open(encoding="utf-8", errors="replace"),1):
        if len(line)>1024:
            continue
        decl = re.match(r'^(?:static\s+)?(func|signal|class_name)\s+(\w+)',line)
        if decl:
            kind,name = decl.groups()
            uid = f"{file}::{name}"
            node(uid,f"{path.stem}.{name}",file,i)
            edge(file,uid,"defines",file,i)
            if kind=="class_name":
                names[name].append(uid)
        for ref in re.findall(r'["\x27]res://([^"\x27\s]+)["\x27]',line):
            if ref in files:
                edge(file,ref,"inherits" if line.startswith("extends ") else "loads",file,i)
        include = re.match(r'^\s*#include\s+"([^"]+)"',line)
        if include:
            target=(path.parent/include[1]).resolve()
            if target.is_relative_to(ROOT) and (ref:=target.relative_to(ROOT).as_posix()) in files:
                edge(file,ref,"includes",file,i)
# Keep declarations and resolve only unambiguous calls on this script.
for file,path in files.items():
    if path.suffix!=".gd":
        continue
    owner=file
    for i,line in enumerate(path.open(encoding="utf-8",errors="replace"),1):
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if not line[0].isspace():
            decl=re.match(r'^(?:static\s+)?func\s+(\w+)',line)
            owner=file+"::"+decl[1] if decl else file
        body=re.sub(r'''("[^"]*"|'[^']*'|#.*$)''','',line)
        for name in re.findall(r'(?<![\w.])(\w+)\s*\(',body):
            target=file+"::"+name
            if target in nodes:
                edge(owner,target,"calls",file,i)
        for name in re.findall(r'\b(\w+)(?=\.new\()',body):
            if len(names[name])==1:
                edge(owner,names[name][0],"creates",file,i)
OUT.mkdir(exist_ok=True)
(OUT/".gdignore").touch()
out=OUT/"graph.json"
if out.exists() and json.loads(out.read_text()).get("graph",{}).get("builder")!="godot_graph":
    raise SystemExit("Another graph exists here, keeping it unchanged.")
content=dict(directed=True,multigraph=False,graph={"builder":"godot_graph"},
             nodes=list(nodes.values()),links=list(links.values()))
tmp=out.with_suffix(".tmp")
tmp.write_text(json.dumps(content,ensure_ascii=False,separators=(',',':')),encoding="utf-8")
tmp.replace(out)
print(len(files),"files,",len(nodes),"nodes,",len(links),"links")


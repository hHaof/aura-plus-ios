#!/usr/bin/env python3
"""Generate a revision manifest; commit it with all updated AURA/Web files."""
import hashlib, json, sys
from pathlib import Path
root=Path(__file__).resolve().parent.parent
rev=int(sys.argv[1]); assert 1 <= rev <= 1000000
files=[]
for p in sorted((root/'AURA/Web').rglob('*')):
    if p.is_file():
        data=p.read_bytes()
        files.append({'path':p.relative_to(root/'AURA/Web').as_posix(),'sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data)})
assert len(files)<=200 and sum(f['bytes'] for f in files)<=25000000
(root/'ota').mkdir(exist_ok=True)
(root/'ota/manifest.json').write_text(json.dumps({'revision':rev,'minNative':2,'files':files},ensure_ascii=False,indent=2)+'\n')

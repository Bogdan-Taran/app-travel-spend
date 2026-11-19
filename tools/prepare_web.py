#!/usr/bin/env python3
"""Run after flutter build web to bundle a versioned offline shell."""
from pathlib import Path
import hashlib, json
root=Path(__file__).resolve().parents[1]
web=root/'build/web'
files=sorted(p for p in web.rglob('*') if p.is_file() and p.name not in {'sw.js','offline-manifest.json','flutter_service_worker.js','.DS_Store'})
hash=hashlib.sha256()
for p in files:
    hash.update(p.relative_to(web).as_posix().encode());hash.update(p.read_bytes())
version=hash.hexdigest()[:20]
(web/'offline-manifest.json').write_text(json.dumps({'version':version,'files':[p.relative_to(web).as_posix() for p in files]}))
(web/'sw.js').write_text((root/'web/sw.js').read_text().replace('__BUILD_VERSION__',version))
print(f'Offline shell ready: {len(files)} files, version {version}')

#!/usr/bin/env python3
"""Reclaim disk by hardlinking identical files (same size+hash) under a root."""
import hashlib, os, sys
root = sys.argv[1] if len(sys.argv) > 1 else os.path.expanduser("~/.cache")
by_size = {}
for dp, _, fs in os.walk(root):
    for fn in fs:
        fp = os.path.join(dp, fn)
        try:
            if os.path.islink(fp): continue
            by_size.setdefault(os.path.getsize(fp), []).append(fp)
        except OSError: pass
saved = 0; linked = 0
def sha(fp):
    h = hashlib.sha256()
    with open(fp, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
    return h.hexdigest()
for size, files in by_size.items():
    if len(files) < 2 or size < 1 << 20: continue   # only dedupe >=1MB
    seen = {}
    for fp in files:
        try: digest = sha(fp)
        except OSError: continue
        if digest in seen:
            keep = seen[digest]
            try:
                if os.stat(fp).st_ino != os.stat(keep).st_ino:
                    os.replace(fp, fp + ".tmp"); os.link(keep, fp); os.remove(fp + ".tmp")
                    saved += size; linked += 1
            except OSError: pass
        else:
            seen[digest] = fp
print(f"  linked {linked} duplicate file(s), reclaimed ~{saved/1e9:.2f} GB")

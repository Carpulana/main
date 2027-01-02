import json, sys, hashlib
src, edits, dst = sys.argv[1:4]
s = open(src, encoding="utf-8").read()
for i, e in enumerate(json.load(open(edits, encoding="utf-8"))):
    n = s.count(e["old"])
    if n != 1:
        sys.exit(f"Edit {i}: Anker {n}x gefunden")
    s = s.replace(e["old"], e["new"])
open(dst, "w", encoding="utf-8").write(s)
print("OK", len(s), hashlib.sha256(s.encode()).hexdigest())

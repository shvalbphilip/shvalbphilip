"""Picks the simulator to test on: newest iOS 26 runtime, preferring iPhone 17 Pro. Prints "<udid> <description>"."""
import json, re, sys
devices = json.load(open(sys.argv[1]))["devices"]
best = None
for runtime, items in devices.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m or int(m.group(1)) < 26:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in items:
        if not d["name"].startswith("iPhone"):
            continue
        rank = (version, d["name"] == "iPhone 17 Pro", d["name"])
        if best is None or rank > best[0]:
            best = (rank, d["udid"], f'{d["name"]},_iOS_{version[0]}.{version[1]}')
if best is None:
    sys.exit("no iOS 26 iPhone simulator available")
print(best[1], best[2])

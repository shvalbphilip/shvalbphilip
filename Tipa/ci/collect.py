"""Copy screenshots exported from the xcresult bundle to stable names, downscaled to JPEG."""
import json, os, subprocess, sys
src, dst = sys.argv[1], sys.argv[2]
manifest = json.load(open(os.path.join(src, "manifest.json")))
for test in manifest:
    for att in test.get("attachments", []):
        human = att.get("suggestedHumanReadableName", "")
        name = human.split("_0_")[0] if "_0_" in human else os.path.splitext(human)[0]
        f = os.path.join(src, att["exportedFileName"])
        if not f.lower().endswith((".png", ".jpg", ".jpeg", ".heic")):
            continue
        out = os.path.join(dst, name + ".jpg")
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "70", "-Z", "1400", f, "--out", out],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

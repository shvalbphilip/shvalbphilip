"""Builds the landing page from page.tpl.html by inlining simulator screenshots from ../evidence/shots.
Outputs: index.html (standalone, for any static host) and, when a path is given, a body-only copy."""
import base64, io, re, sys, pathlib
from PIL import Image
here = pathlib.Path(__file__).parent
tpl = (here / "page.tpl.html").read_text(encoding="utf-8")
def img(m):
    im = Image.open(here.parent / "evidence" / "shots" / (m.group(1) + ".jpg")).convert("RGB")
    im = im.resize((400, round(im.height * 400 / im.width)), Image.LANCZOS)
    buf = io.BytesIO(); im.save(buf, "JPEG", quality=72, optimize=True)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()
body = re.sub(r"\{\{img:([\w-]+)\}\}", img, tpl)
(here / "index.html").write_text('<!doctype html>\n<html lang="he" dir="rtl"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head><body style="margin:0">\n' + body + "\n</body></html>\n", encoding="utf-8")
if len(sys.argv) > 1: pathlib.Path(sys.argv[1]).write_text(body, encoding="utf-8")
print(len(body) // 1024, "KB")

# Puts the pictures of each scene on one sheet and prints them into the log.
import glob, os, re, base64, io, sys
from PIL import Image, ImageDraw
groups = {}
for f in glob.glob('shots/*.png'):
    m = re.match(r'(.*)-(\d+)\.png', os.path.basename(f)); groups.setdefault(m[1], []).append((int(m[2]), f))
only = sys.argv[1:] or None
for name in sorted(groups):
    if only and not any(name.startswith(o) for o in only): continue
    ims = []
    for t, f in sorted(groups[name]):
        im = Image.open(f).convert('RGB'); H = 1000 if name.startswith("p-") else 330 if name[:2] in ("k-","l-","m-","n-","o-","i-") else 230; k = H / im.height
        im = im.resize((max(1, int(im.width * k)), H), Image.LANCZOS); ImageDraw.Draw(im).text((4, 2), str(t / 10), fill=(255, 255, 0)); ims.append(im)
    rows, row, w = [], [], 0
    for im in ims:
        if row and w + im.width > 1500: rows.append(row); row, w = [], 0
        row.append(im); w += im.width + 4
    rows.append(row)
    sheet = Image.new('RGB', (max(sum(i.width + 4 for i in r) for r in rows), (H + 4) * len(rows)))
    for y, r in enumerate(rows):
        x = 0
        for im in r: sheet.paste(im, (x, y * (H + 4))); x += im.width + 4
    out = io.BytesIO(); sheet.save(out, 'JPEG', quality=72)
    print(f'PIC {name} ' + base64.b64encode(out.getvalue()).decode(), flush=True)

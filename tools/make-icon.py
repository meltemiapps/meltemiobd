# Crops Evangelos's design to its glass tile, fills the four corners outside the tile's rounding with the tile's own edge colour,
# and writes an opaque 1024 px icon (iOS applies its own corner mask).
import sys, math
from PIL import Image
src, out, logo = sys.argv[1], sys.argv[2], sys.argv[3]
im = Image.open(src).convert('RGB')
L, R = 134, 890
tile = im.crop((L, L, R, R))
n = tile.size[0]
px = tile.load()
r = 164
inset = 6
for (cx, cy) in [(r, r), (n - 1 - r, r), (r, n - 1 - r), (n - 1 - r, n - 1 - r)]:
    # colour just inside the tile at this corner
    sx = int(cx + (-1 if cx < n / 2 else 1) * (r - 18) / math.sqrt(2))
    sy = int(cy + (-1 if cy < n / 2 else 1) * (r - 18) / math.sqrt(2))
    fill = px[sx, sy]
    for y in range(n):
        for x in range(n):
            inx = (x < cx) if cx < n / 2 else (x > cx)
            iny = (y < cy) if cy < n / 2 else (y > cy)
            if inx and iny and math.hypot(x - cx, y - cy) > r - inset:
                px[x, y] = fill
icon = tile.resize((1024, 1024), Image.LANCZOS)
icon.save(out, 'PNG')
icon.resize((512, 512), Image.LANCZOS).save(logo, 'PNG')
print('ok', icon.mode, icon.size)

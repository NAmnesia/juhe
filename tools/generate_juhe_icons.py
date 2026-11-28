import os
from PIL import Image

src_path = r'C:\Users\Amnesia\.gemini\antigravity\brain\d5fcef37-b46a-4823-a1e4-3064788c4a34\juhe_constructivist_icon_final_1795864877352.jpg'
project = r'd:\gemini\juhe'
res = os.path.join(project, 'android', 'app', 'src', 'main', 'res')
brand_dir = os.path.join(project, 'assets', 'branding')
os.makedirs(brand_dir, exist_ok=True)

img = Image.open(src_path).convert('RGBA')
bg_px = img.getpixel((10, 10))
bg_hex = '#{:02X}{:02X}{:02X}'.format(bg_px[0], bg_px[1], bg_px[2])
print('Detected background:', bg_hex)

master = img.resize((1024, 1024), Image.Resampling.LANCZOS)
master.save(os.path.join(brand_dir, 'juhe_icon_master.png'))

def make_fg_and_mono(size, scale):
    canvas_fg = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    canvas_mono = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    side = int(round(size * scale))
    resized = img.resize((side, side), Image.Resampling.LANCZOS)
    px = resized.load()
    fg_img = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    mono_img = Image.new('RGBA', (side, side), (0, 0, 0, 0))
    fg_px = fg_img.load()
    mono_px = mono_img.load()
    br, bg, bb = bg_px[0], bg_px[1], bg_px[2]
    for y in range(side):
        for x in range(side):
            r, g, b, _ = px[x, y]
            dist = ((r - br) ** 2 + (g - bg) ** 2 + (b - bb) ** 2) ** 0.5
            alpha = int(max(0, min(255, (dist - 12.0) / 36.0 * 255.0)))
            if alpha > 0:
                fg_px[x, y] = (r, g, b, alpha)
                mono_px[x, y] = (24, 24, 24, alpha)
    offset = (size - side) // 2
    canvas_fg.paste(fg_img, (offset, offset), fg_img)
    canvas_mono.paste(mono_img, (offset, offset), mono_img)
    return canvas_fg, canvas_mono

fg_432, mono_432 = make_fg_and_mono(432, 0.66)
nodpi = os.path.join(res, 'drawable-nodpi')
os.makedirs(nodpi, exist_ok=True)
fg_432.save(os.path.join(nodpi, 'ic_juhe_foreground.png'))
mono_432.save(os.path.join(nodpi, 'ic_juhe_monochrome.png'))

densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
for d, sz in densities.items():
    out = Image.new('RGB', (sz, sz), (bg_px[0], bg_px[1], bg_px[2]))
    side = int(round(sz * 0.90))
    r = img.resize((side, side), Image.Resampling.LANCZOS).convert('RGB')
    off = (sz - side) // 2
    out.paste(r, (off, off))
    mdir = os.path.join(res, f'mipmap-{d}')
    os.makedirs(mdir, exist_ok=True)
    out.save(os.path.join(mdir, 'ic_launcher.png'))

os.makedirs(os.path.join(res, 'values'), exist_ok=True)
with open(os.path.join(res, 'values', 'juhe_icon.xml'), 'w', encoding='utf-8') as f:
    f.write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<resources>\n'
        f'    <color name="juhe_icon_background">{bg_hex}</color>\n'
        '</resources>\n'
    )

os.makedirs(os.path.join(res, 'drawable'), exist_ok=True)
with open(os.path.join(res, 'drawable', 'ic_juhe_foreground_layer.xml'), 'w', encoding='utf-8') as f:
    f.write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<bitmap xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:src="@drawable/ic_juhe_foreground"\n'
        '    android:gravity="fill"\n'
        '    android:filter="true" />\n'
    )

with open(os.path.join(res, 'drawable', 'ic_juhe_monochrome_layer.xml'), 'w', encoding='utf-8') as f:
    f.write(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<bitmap xmlns:android="http://schemas.android.com/apk/res/android"\n'
        '    android:src="@drawable/ic_juhe_monochrome"\n'
        '    android:gravity="fill"\n'
        '    android:filter="true" />\n'
    )

for v in (26, 33):
    vdir = os.path.join(res, f'mipmap-anydpi-v{v}')
    os.makedirs(vdir, exist_ok=True)
    mono_line = '    <monochrome android:drawable="@drawable/ic_juhe_monochrome_layer" />\n' if v >= 33 else ''
    with open(os.path.join(vdir, 'ic_launcher.xml'), 'w', encoding='utf-8') as f:
        f.write(
            '<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/juhe_icon_background" />\n'
            '    <foreground android:drawable="@drawable/ic_juhe_foreground_layer" />\n'
            f'{mono_line}'
            '</adaptive-icon>\n'
        )

print('ALL ANDROID ICON ASSETS GENERATED OK')

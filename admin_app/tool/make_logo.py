"""Builds the admin app's logo and launcher icons from the VPN mark:
the shield on deep navy, with an "admin person" badge.

    python tool/make_logo.py
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MARK = os.path.join(ROOT, '..', 'client', 'assets', 'brand', 'mark.png')
S = 1024


def gradient(top, bottom):
    strip = Image.new('RGB', (1, S))
    for y in range(S):
        t = y / (S - 1)
        strip.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return strip.resize((S, S)).convert('RGBA')


def person_badge(size):
    """Gold disc with a white ring and a head-and-shoulders figure (drawn 4x)."""
    n = size * 4
    img = Image.new('RGBA', (n, n))
    d = ImageDraw.Draw(img)
    d.ellipse((0, 0, n - 1, n - 1), fill=(255, 255, 255, 255))
    ring = n * 0.06
    d.ellipse((ring, ring, n - ring, n - ring), fill=(245, 166, 35, 255))
    navy = (13, 20, 56, 255)
    d.ellipse((n * 0.36, n * 0.19, n * 0.64, n * 0.47), fill=navy)
    body = Image.new('RGBA', (n, n))
    ImageDraw.Draw(body).rounded_rectangle(
        (n * 0.23, n * 0.52, n * 0.77, n * 1.1), radius=n * 0.24, fill=navy)
    inner = Image.new('L', (n, n))
    ImageDraw.Draw(inner).ellipse((ring, ring, n - ring, n - ring), fill=255)
    img.paste(body, (0, 0), Image.composite(body.split()[3], Image.new('L', (n, n)), inner))
    return img.resize((size, size), Image.LANCZOS)


def emblem(mark_width):
    """Mark plus badge on a transparent square."""
    canvas = Image.new('RGBA', (S, S))
    mark = Image.open(MARK).convert('RGBA')
    mark = mark.crop(mark.getbbox())
    h = round(mark.height * mark_width / mark.width)
    mark = mark.resize((mark_width, h), Image.LANCZOS)
    left, top = (S - mark_width) // 2, (S - h) // 2
    canvas.alpha_composite(mark, (left, top))
    badge = person_badge(round(mark_width * 0.47))
    canvas.alpha_composite(
        badge,
        (left + mark_width - round(badge.width * 0.72),
         top + h - round(badge.height * 0.80)))
    return canvas


def save(img, size, *path):
    out = os.path.join(ROOT, *path)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(out)


def main():
    background = gradient((24, 40, 110), (7, 11, 28))
    full = background.copy()
    full.alpha_composite(emblem(640))

    res = ('android', 'app', 'src', 'main', 'res')
    for name, scale in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
        save(full, round(48 * scale), *res, f'mipmap-{name}', 'ic_launcher.png')
        # Adaptive icon: 108dp, of which the middle 66dp is never cut off.
        save(emblem(560), round(108 * scale), *res, f'drawable-{name}', 'ic_launcher_foreground.png')
        save(background, round(108 * scale), *res, f'drawable-{name}', 'ic_launcher_background.png')

    xml = os.path.join(ROOT, *res, 'mipmap-anydpi-v26', 'ic_launcher.xml')
    os.makedirs(os.path.dirname(xml), exist_ok=True)
    with open(xml, 'w', encoding='utf-8', newline='\n') as f:
        f.write('<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@drawable/ic_launcher_background"/>\n'
                '    <foreground android:drawable="@drawable/ic_launcher_foreground"/>\n'
                '</adaptive-icon>\n')

    save(emblem(820), 512, 'assets', 'logo.png')
    save(full, 512, 'assets', 'icon-preview.png')


if __name__ == '__main__':
    main()

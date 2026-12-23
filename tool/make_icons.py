"""Makes the icons of よみごろ, an open book as the letter Y with a bookmark
for its stem, for Android, iOS and the app from tool/icon.png.

Usage: uv run --with pillow python tool/make_icons.py . <out>

<out> gets a sheet of them to look at.
"""
import json
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw

repo, out = sys.argv[1], sys.argv[2]
os.makedirs(out, exist_ok=True)

# also ic_launcher_background in android/app/src/main/res/values/colors.xml
INDIGO = '#1E1B4B'

ART = Image.open(f'{repo}/tool/icon.png').convert('RGBA')


def _circle():
    """The middle of the art and how far it reaches from there"""
    small = 256
    alpha = ART.getchannel('A').resize((small, small), Image.LANCZOS)
    dots = [(x, y) for y in range(small) for x in range(small)
            if alpha.getpixel((x, y)) >= 64]
    xs, ys = [x for x, _ in dots], [y for _, y in dots]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    k = ART.width / small
    reach = max(math.hypot(x - cx, y - cy) for x, y in dots)
    return (cx + 0.5) * k, (cy + 0.5) * k, (reach + 0.5) * k


CX, CY, RADIUS = _circle()

# The share of a side the radius of the art has. On an adaptive icon
# (108dp, 72 of them seen) it stays within the safe zone of 66dp; on a
# whole square it is as large as it looks there.
ADAPTIVE = 30 / 108
FULL = 0.43
SEEN = 72 / 108


def place(size, share, art=ART):
    """The art on a clear square, in the middle"""
    side = round(ART.width * share * size / RADIUS)
    left = round(size / 2 - CX * side / ART.width)
    top = round(size / 2 - CY * side / ART.width)
    square = Image.new('RGBA', (size, size))
    square.paste(art.resize((side, side), Image.LANCZOS), (left, top))
    return square


def mask(size, shape):
    big = Image.new('L', (size * 4, size * 4))
    draw = ImageDraw.Draw(big)
    box = (0, 0, size * 4 - 1, size * 4 - 1)
    if shape == 'round':
        draw.ellipse(box, fill=255)
    else:
        draw.rounded_rectangle(box, size * 4 * 180 / 1024, fill=255)
    return big.resize((size, size), Image.LANCZOS)


def icon(size, shape=None, share=FULL, color=INDIGO, art=ART):
    image = Image.new('RGBA', (size, size), color)
    image.alpha_composite(place(size, share, art))
    if shape:
        image.putalpha(mask(size, shape))
    return image


def one_colour(color='#000000'):
    """In one colour the pages are told apart by how much of it they have"""
    light = ART.convert('RGB').getchannel('G')
    red = ART.convert('RGB').getchannel('R')
    # the corner and the end of the bookmark, which are orange, are full
    strength = ImageChops.lighter(
        light.point([min(255, round(105 + v * 0.8)) for v in range(256)]),
        red.point([255 if v > 200 else 0 for v in range(256)]))
    image = Image.new('RGBA', ART.size, color)
    image.putalpha(ImageChops.multiply(ART.getchannel('A'), strength))
    return image


MONO = one_colour()

res = f'{repo}/android/app/src/main/res'
for folder, scale in {
        'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}.items():
    os.makedirs(f'{res}/drawable-{folder}', exist_ok=True)
    layer = round(108 * scale)
    place(layer, ADAPTIVE).save(
        f'{res}/drawable-{folder}/ic_launcher_foreground.png', optimize=True)
    place(layer, ADAPTIVE, MONO).save(
        f'{res}/drawable-{folder}/ic_launcher_monochrome.png', optimize=True)
    # before Android 8: a rounded square and a circle
    size = round(48 * scale)
    icon(size, 'square').save(f'{res}/mipmap-{folder}/ic_launcher.png')
    icon(size, 'round', ADAPTIVE / SEEN).save(f'{res}/mipmap-{folder}/ic_launcher_round.png')

# iOS: opaque squares, the system rounds the corners
appicon = f'{repo}/ios/Runner/Assets.xcassets/AppIcon.appiconset'
for image in json.load(open(f'{appicon}/Contents.json'))['images']:
    points = float(image['size'].split('x')[0])
    size = round(points * int(image['scale'][0]))
    icon(size).convert('RGB').save(f'{appicon}/{image["filename"]}')

# the logo in the app, the stores and the README
icons = f'{repo}/assets/icons'
icon(512, 'square').save(f'{icons}/icon_cropped.png', optimize=True)
icon(1024).convert('RGB').save(f'{icons}/gplay-icon.png', optimize=True)
for path in ('doc/gplay/gplay-icon.png',
             'fastlane/metadata/android/en-US/images/icon.png'):
    icon(512).save(f'{repo}/{path}', optimize=True)
icon(224, 'square').save(f'{repo}/doc/media/icon.png', optimize=True)

# a sheet to look at: as in a store, masked by a launcher, themed, small
sheet = Image.new('RGB', (1420, 360), '#DDDDDD')
themed = one_colour('#1B3A6B')
x = 20
for image in (
        icon(300, 'square'),
        icon(300, 'round', ADAPTIVE / SEEN),
        icon(300, 'square', ADAPTIVE / SEEN),
        icon(300, 'round', ADAPTIVE / SEEN, '#D8E2FF', themed)):
    sheet.paste(image, (x, 30), image)
    x += 320
for size, y in ((48, 60), (24, 140)):
    image = icon(size, 'round', ADAPTIVE / SEEN)
    sheet.paste(image, (1322, y), image)
sheet.save(f'{out}/sheet.png')

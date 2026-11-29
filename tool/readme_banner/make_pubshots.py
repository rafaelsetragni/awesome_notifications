"""Builds the pub.dev screenshot of each package (packages/<name>/screenshots/,
declared under `screenshots:` in its pubspec): the final notification on iOS
(left) and on Android (right), over the README showcase background.

    python3 make_pubshots.py <screens_dir> <out_dir> [package ...]

<screens_dir> holds the device screenshots named below: full iPhone screens
(1179x2556) and Android shade cards (tool card.py of the showcase images).
Needs Pillow.
"""
import sys, importlib.util
from PIL import Image, ImageDraw, ImageFilter, ImageFont

import os
REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
SRC = sys.argv[1].rstrip('/') + '/'
spec = importlib.util.spec_from_file_location('ms', REPO + '/tool/readme_banner/make_showcase.py')
ms = importlib.util.module_from_spec(spec); spec.loader.exec_module(ms)
# Square: pub.dev shows the first screenshot as a square thumbnail.
W, H = 1200, 1200
ms.W, ms.H = W, H
COL_W, GAP = 560, 28
CHIP_H, CHIP_GAP = 56, 64
MAX_H = H - 2 * 60 - CHIP_H - CHIP_GAP
FONT = '/System/Library/Fonts/SFNS.ttf'

def rounded(img, r):
    m = Image.new('L', (img.width * 4, img.height * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, m.width - 1, m.height - 1], r * 4, fill=255)
    out = img.convert('RGBA'); out.putalpha(m.resize(img.size, Image.LANCZOS)); return out

def group(src, rects, r=60):
    """Only the given rounded rects of a screenshot, on a transparent canvas."""
    im = Image.open(SRC + src).convert('RGB')
    x0 = min(a[0] for a in rects); y0 = min(a[1] for a in rects)
    x1 = max(a[2] for a in rects); y1 = max(a[3] for a in rects)
    out = Image.new('RGBA', (x1 - x0, y1 - y0), (0, 0, 0, 0))
    for a in rects:
        # a few px inside the edges: the crop must not catch the wallpaper
        b = (a[0] + INSET, a[1] + INSET, a[2] - INSET, a[3] - INSET - 4)
        piece = rounded(im.crop(b), a[4] if len(a) > 4 else r)
        out.paste(piece, (a[0] - x0, a[1] - y0), piece)
    return out

def card(src, r=48, box=None, top=6):
    im = Image.open(SRC + src).convert('RGB')
    # the shade crop starts on the row above's rounded corner: skip it
    im = im.crop(box or (2, top, im.width - 2, im.height - 2))
    return rounded(im, r)

PURPLE = (115, 11, 178)
ANDROID_GREEN = (61, 220, 132)

def android_head(size, color):
    """The Android robot's head, drawn as a vector (4x supersampled); the eyes
    are cut out, so the background shows through them."""
    k = 4; S = size * k
    im = Image.new('RGBA', (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    top, bottom = S * 0.30, S * 0.86
    d.pieslice([0, top, S - 1, top + 2 * (bottom - top)], 180, 360, fill=color)
    w = round(S * 0.06)
    d.line([(S * 0.30, top + S * 0.10), (S * 0.18, S * 0.10)], fill=color, width=w)
    d.line([(S * 0.70, top + S * 0.10), (S * 0.82, S * 0.10)], fill=color, width=w)
    for cx in (S * 0.33, S * 0.67):
        r = S * 0.055; cy = top + (bottom - top) * 0.55
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(0, 0, 0, 0))
    return im.resize((size, size), Image.LANCZOS)

def chip(canvas, cx, y, text, icon):
    """A white platform icon, then the chip with the platform name; the pair is
    centered on cx."""
    d = ImageDraw.Draw(canvas)
    f = ImageFont.truetype(FONT, 34)
    icon_w, gap, pad, h = 100, 20, 28, 56
    chip_w = pad + d.textlength(text, font=f) + pad
    x0 = cx - (icon_w + gap + chip_w) / 2
    if icon == 'apple':
        d.text((x0 + icon_w / 2, y + h / 2 - 7), '\uf8ff', font=ImageFont.truetype(FONT, 106),
               fill='white', anchor='mm')
    else:
        head = android_head(icon_w, (255, 255, 255, 255))
        canvas.alpha_composite(head, (round(x0), round(y + (h - icon_w) / 2 - 14)))
    c0 = x0 + icon_w + gap
    d.rounded_rectangle([c0, y, c0 + chip_w, y + h], h / 2, fill=(255, 255, 255, 235))
    d.text((c0 + chip_w / 2, y + h / 2), text, font=f, fill=PURPLE, anchor='mm')

def fit(items):
    """Every item of a column shares one scale, so their relative sizes stay
    true; the column fits COL_W wide and the space below the chips high."""
    s = min(COL_W / max(i.width for i in items),
            (MAX_H - GAP * (len(items) - 1)) / sum(i.height for i in items))
    items = [i.resize((round(i.width * s), round(i.height * s)), Image.LANCZOS) for i in items]
    return items, sum(i.height for i in items) + GAP * (len(items) - 1)

def column(canvas, cx, top, items, height):
    y = top + 0.0
    for i in items:
        x = round(cx - i.width / 2)
        sh = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
        a = i.split()[3].point(lambda v: v * 0.45)
        blk = Image.new('RGBA', i.size, (20, 0, 40, 255)); blk.putalpha(a)
        sh.paste(blk, (x + 6, round(y) + 14), blk)
        canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(18)))
        canvas.alpha_composite(i, (x, round(y)))
        y += i.height + GAP

C = (48, 1131)  # iOS card edges
INSET = 8
PKGS = {
 'awesome_notifications': (
    [group('ios_core_lock.png', [(C[0], 1348, C[1], 2356)])],
    [card('core_bigpic_card.png'), card('core_actions_card.png')]),
 'awesome_notifications_fcm': (
    [group('ios_fcm_lock.png', [(C[0], 998, C[1], 2042), (221, 2097, 960, 2402, 56)])],
    [card('fcm_push_card.png')]),
 'awesome_notifications_schedules': (
    [group('ios_sched_now.png', [(C[0], 1309, C[1], 2355)])],
    [card('schedules_bigpic_card.png')]),
 'awesome_notifications_localizations': (
    [group('ios_loc_de.png', [(C[0], 886, C[1], 2043), (216, 2093, 960, 2403, 56)])],
    [card('loc_zh_card.png')]),
 'awesome_notifications_chat': (
    [group('ios_chat_lock.png', [(C[0], 1886, C[1], 2080)]),
     group('ios_chat_group.png', [(C[0], 1936, C[1], 2166)])],
    [card('chat_ana_card.png'), card('chat_group_card.png')]),
 'awesome_notifications_live_activities': (
    [group('ios_live_lock.png', [(43, 1750, 1135, 2168)]),
     group('ios_live_match_now.png', [(42, 1693, 1137, 2169)])],
    [card('live_delivery_card.png'), card('live_match_card.png')]),
 'awesome_notifications_calls': (
    [card('ios_calls_lock.png', r=110, top=0)],
    [card('calls_fullscreen_samsung.png', r=100, top=0)]),
}

def media():
    # the media screenshots are smaller (364 / 355 px wide), so their own crops
    ios = Image.open(SRC + 'ios_media_lock.png').convert('RGB')
    android = Image.open(SRC + 'android_media_shade.png').convert('RGB')
    return ([rounded(ios.crop((16, 518, 349, 668)), 18)],
            [rounded(android.crop((15, 153, 340, 292)), 16)])

def build(name):
    ios, android = media() if name == 'awesome_notifications_media' else PKGS[name]
    canvas = ms.background().convert('RGBA')
    ios, hi = fit(ios); android, ha = fit(android)
    # chips and notifications centered together, each column on the same top
    block = CHIP_H + CHIP_GAP + max(hi, ha)
    y0 = (H - block) / 2
    chip(canvas, W / 4, y0, 'iOS', 'apple'); chip(canvas, 3 * W / 4, y0, 'Android', 'android')
    top = y0 + CHIP_H + CHIP_GAP
    column(canvas, W / 4, top, ios, hi); column(canvas, 3 * W / 4, top, android, ha)
    return canvas.convert('RGB')

if __name__ == '__main__':
    out = sys.argv[2]
    names = sys.argv[3:] or list(PKGS) + ['awesome_notifications_media']
    for n in names:
        build(n).save(f'{out}/{n}.jpg', quality=88, optimize=True)
        print(n)

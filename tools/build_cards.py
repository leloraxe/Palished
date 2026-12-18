#!/usr/bin/env python3
"""The Palished listing cards, 1280 x 720, in the boards' style shared with Reprisal and Growing Grounds: their dark
radial ground, a corner frame in the mod's colour, the emblem (the logo alone, without its square ground) before an
italic title, and the game captures each in a panel darker than the ground. No footer line: what the pictures are is
said once, on the listing page.
Game pixels are cropped from in-game captures and never retouched; small ones are enlarged by whole pixels (nearest),
a whole game window is reduced to fit.
usage: build_cards.py <captures folder> <output folder> [--minimap]
The captures folder holds the files named in CAPTURES below (Palished/.local/cards-140-20261205/shots and the earlier
captures copied beside them), and the November durability card as durability-card-1116.png."""
import base64, io, os, subprocess, sys
from PIL import Image

SHOTS, OUT = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
W, H = 1280, 720
INK, MUTED, SOFT = '#ffffff', '#9db4c4', '#cfeef7'
ICE, RED = '#a6f0ff', '#ff6b5e'
BG_IN, BG_MID, BG_OUT = '#22394b', '#14283a', '#0a1622'   # Reprisal's settings board
PANEL, PANEL_EDGE = '#050d15', ICE                         # darker than every part of the ground
LEFT, RIGHT, TOP, BOTTOM = 64, W - 64, 200, 664            # the content box, inside the corner frame

# The emblem: the logo of .local/identity-20261109/previews/palished-icon.svg without its square ground, its dark half and the dark
# outline that parted the gleam from the slot on that ground.
EMBLEM = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="68 48 396 396">
<path d="M384 128V437.33H74.67Z" fill="#84dcf1"/>
<path d="M384 128V150.63L97.29 437.33H74.67Z" fill="#a6f0ff"/>
<rect x="80" y="133.33" width="298.67" height="298.67" fill="none" stroke="#a6f0ff" stroke-width="10.67"/>
<path d="M384 56.32 404.27 107.73 455.68 128 404.27 148.27 384 199.68 363.73 148.27 312.32 128 363.73 107.73Z" fill="#d9f9ff"/>
<path d="M384 128 384 53.33 362.88 106.88 309.33 128Z" fill="#ecfcff"/>
<path d="M384 128 384 53.33 405.12 106.88 458.67 128Z" fill="#ffffff"/>
<path d="M384 128 309.33 128 362.88 149.12 384 202.67Z" fill="#b9f3ff"/>
<path d="M384 128 458.67 128 405.12 149.12 384 202.67Z" fill="#d9f9ff"/>
</svg>'''


def uri(im):
    buf = io.BytesIO()
    im.save(buf, 'PNG')
    return 'data:image/png;base64,' + base64.b64encode(buf.getvalue()).decode()


def picture(path, box, fit_w=None, fit_h=None, scale=None):
    """A crop of a capture: enlarged by a whole number (nearest), or reduced to fit the given room (Lanczos)."""
    im = Image.open(path if os.path.isabs(path) else os.path.join(SHOTS, path)).convert('RGB').crop(box)
    if scale is None:
        scale = min((fit_w or 10**6) / im.width, (fit_h or 10**6) / im.height)
        if scale >= 1:
            scale = int(scale)
    if scale >= 1:
        im = im.resize((im.width * int(scale), im.height * int(scale)), Image.NEAREST)
    else:
        im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    return im


def place(im, x, y):
    return (f'<image x="{x}" y="{y}" width="{im.width}" height="{im.height}" href="{uri(im)}" '
            'style="image-rendering:pixelated"/>')


def text(x, y, s, size, color, weight=400, italic=False, anchor='start'):
    s = s.replace('&', '&amp;').replace('<', '&lt;')
    style = ' font-style="italic"' if italic else ''
    return (f'<text x="{x}" y="{y}" font-family="Fira Sans" font-size="{size}" font-weight="{weight}"{style} '
            f'fill="{color}" text-anchor="{anchor}">{s}</text>')


def panel(x, y, w, h):
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="6" fill="{PANEL}" fill-opacity="0.72" '
            f'stroke="{PANEL_EDGE}" stroke-opacity="0.22" stroke-width="1.5"/>')


def framed(im, x, y, w=None, h=None, pad=14):
    """A picture in its panel; the panel takes the picture's size plus the padding unless given, the picture centred."""
    w = w or im.width + 2 * pad
    h = h or im.height + 2 * pad
    return panel(x, y, w, h) + '\n' + place(im, x + (w - im.width) // 2, y + (h - im.height) // 2), w, h


def keycap(x, y, key, size=40):
    w = int(size * 0.62 * len(key) + size * 0.9)
    h = int(size * 1.6)
    return (f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="{PANEL}" fill-opacity="0.72" stroke="{ICE}" '
            f'stroke-width="2.5"/>' + text(x + w / 2, y + h * 0.7, key, size, ICE, 600, anchor='middle')), w, h


def card(name, title, subtitle, body):
    emblem = 'data:image/svg+xml;base64,' + base64.b64encode(EMBLEM.encode()).decode()
    corners = ''.join(f'<polyline points="{p}"/>' for p in
                      ('64,34 34,34 34,64', '1216,34 1246,34 1246,64', '64,686 34,686 34,656', '1216,686 1246,686 1246,656'))
    svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs><radialGradient id="bg" cx="0.3" cy="0.2" r="1.05"><stop offset="0" stop-color="{BG_IN}"/><stop offset="0.5" stop-color="{BG_MID}"/><stop offset="1" stop-color="{BG_OUT}"/></radialGradient></defs>
<rect width="{W}" height="{H}" fill="url(#bg)"/>
<g fill="none" stroke="{ICE}" stroke-width="3" stroke-opacity="0.85">{corners}</g>
<image x="{LEFT}" y="70" width="84" height="84" href="{emblem}"/>
{text(LEFT + 104, 124, title, 54, INK, 700, True)}
{text(LEFT + 106, 162, subtitle, 24, ICE, 500)}
{body}
</svg>'''
    path = os.path.join(OUT, name + '.svg')
    open(path, 'w').write(svg)
    subprocess.run(['rsvg-convert', path, '-o', os.path.join(OUT, name + '.png')], check=True)
    os.remove(path)
    print(name)


def row(items, y, gap=40):
    """Panels side by side, centred in the content box; each item: (svg, width)."""
    total = sum(w for _, w in items) + gap * (len(items) - 1)
    x, out = (W - total) // 2, []
    for draw, w in items:
        out.append(draw(x))
        x += w + gap
    return '\n'.join(out)


if sys.argv[3:] == ['--minimap']:
    # The three gameplay captures are embedded as-is. Each viewport shows the minimap alone.
    panels = [
        ('m25b-normal-crop.png', '4 5 255 255', 'Find your base', 'See the way home at a glance.'),
        ('m25b-vivid-crop.png', '4 5 255 255', 'Spot wild Pals', 'Turn on portraits and effigies.'),
        ('turn-a-mini.png', '11 52 379 379', 'Explore underground', 'See the floor of a dungeon.'),
    ]
    body = ''
    for x, (filename, view, label, detail) in zip((250, 640, 1030), panels):
        path = os.path.join(SHOTS, filename)
        with Image.open(path) as shot:
            width, height = shot.size
        with open(path, 'rb') as source:
            png = base64.b64encode(source.read()).decode()
        body += panel(x - 184, 200, 368, 446)
        body += (f'<svg x="{x - 156}" y="218" width="312" height="312" viewBox="{view}" overflow="hidden">'
                 f'<image width="{width}" height="{height}" href="data:image/png;base64,{png}"/></svg>')
        body += text(x, 577, label, 30, INK, 700, anchor='middle')
        body += text(x, 613, detail, 21, SOFT, anchor='middle')
    card('card-minimap', 'A minimap for your adventures',
         'Choose Round or Square in Settings  ›  Mod Settings  ›  Palished. Zoom with + and − as you play.', body)
    sys.exit(0)


# 1. Durability: the two HUD captures of the November card (already enlarged twice there), each in a panel with its line.
def durability():
    old = 'durability-card-1116.png'   # the November card's two HUD captures (git: assets/showcase/card-durability.png before 1.4.0)
    parts = []
    for i, (box, big, color, line) in enumerate([
            ((714, 182, 1212, 400), '81 %', INK, 'a compact bar and percentage'),
            ((712, 425, 1212, 622), '10 %', RED, 'red below 20 %, like the game\'s gauge')]):
        im = picture(old, box, scale=1)
        x = LEFT + i * 584
        p, w, h = framed(im, x, TOP + 10, w=568, h=im.height + 28)
        parts += [p, text(x + 18, TOP + h + 84, big, 64, color, 700, True), text(x + 160, TOP + h + 78, line, 24, SOFT, 500, True)]
    return '\n'.join(parts)


card('card-durability', 'Durability at a glance', 'Your equipped tool\'s condition, right in the weapon HUD.', durability())


# 2. Repairs: the whole repair bench (weapons, armour, shield, the item and both buttons), and the two keys.
def repairs():
    room = BOTTOM - TOP - 28
    tools = picture('repair-1.png', (408, 218, 584, 702), fit_h=room)       # weapons, armour, shield
    item = picture('repair-1.png', (1172, 205, 1566, 800), fit_h=room)      # the item, its cost, both buttons
    p1, w1, _ = framed(tools, LEFT, TOP)
    p2, w2, _ = framed(item, LEFT + w1 + 24, TOP)
    x = LEFT + w1 + w2 + 24 + 48
    k1, _, h1 = keycap(x, TOP + 40, 'R')
    k2, _, h2 = keycap(x, TOP + 230, 'Ctrl+R')
    return '\n'.join([p1, p2, k1, text(x, TOP + 40 + h1 + 42, 'Repair the selected item', 26, INK, 600, True),
                      k2, text(x, TOP + 230 + h2 + 42, 'Repair All', 26, INK, 600, True),
                      text(x, TOP + 230 + h2 + 76, 'with the game\'s confirmation', 21, SOFT, 400, True),
                      text(x, BOTTOM - 8, 'The game\'s own repair costs', 21, MUTED, 400, True)])


card('card-repairs', 'Repair with a keypress', 'At a repair bench, no more hunting for the button.', repairs())


# 3. Inventory: the same equipment screen, the game's layout and Palished's, same gear, same crop.
def inventory():
    box = (822, 176, 1388, 868)
    parts = []
    for i, (shot, label) in enumerate([('inventory-vanilla.png', 'The game'), ('inventory-palished.png', 'Palished')]):
        im = picture(shot, box, fit_h=BOTTOM - TOP - 64)
        x = W // 2 - 30 - im.width - 28 if i == 0 else W // 2 + 30
        p, w, h = framed(im, x, TOP + 44)
        parts += [p, text(x + w / 2, TOP + 30, label, 26, ICE if i else MUTED, 600, True, 'middle')]
    parts.append(text(W // 2, TOP + 44 + (BOTTOM - TOP - 64) // 2 + 30, '→', 44, ICE, 700, anchor='middle'))
    return '\n'.join(parts)


card('card-inventory', 'A tidier inventory', 'Equipment columns line up, and ammo gets its own slot.', inventory())


# 3b. The ammo slot (1.5.0): the inventory reduced to fit, and the Sphere Module and Ammo boxes at twice their size.
def ammo():
    shot = '/home/pkseguin/Documents/palworld-mods/Palished/.local/quality-of-life-20261211/shots/inventory-palished-150.png'
    whole = picture(shot, (244, 120, 1420, 846), fit_h=432)
    boxes = picture(shot, (1258, 640, 1372, 856), scale=2)
    return row([(lambda x: framed(whole, x, TOP - 6)[0], whole.width + 28),
                (lambda x: framed(boxes, x, TOP - 6)[0], boxes.width + 28)], TOP - 6)


card('card-ammo-slot', 'A dedicated ammo slot',
     'Its own box under the Sphere Module, and one inventory slot more, so it takes none of yours.', ammo())


# 4. Bosses on the compass: the November captures of the 1.3.0 card, each in a panel.
REL130 = '/home/pkseguin/Documents/palworld-mods/Palished/.local/release-130-20261128/shots'
DEFEATED = '/home/pkseguin/Documents/palworld-mods/Palished/.local/compass-bosses-20261128/shots/pk-defeated-180m.webp'
SUPPLY = '/home/pkseguin/Documents/palworld-mods/Palished/.local/boussole-20261115/jeu'


def callouts(items, y, scale):
    out = []
    ims = [picture(p, b, scale=scale) for p, b, _, _ in items]
    slot = max(im.width for im in ims) + 60
    out.append(row([((lambda x, im=im, label=label, detail=detail:
                      framed(im, x + (slot - im.width - 28) // 2, y)[0]
                      + text(x + slot / 2, y + im.height + 28 + 40, label, 24, INK, 600, anchor='middle')
                      + text(x + slot / 2, y + im.height + 28 + 70, detail, 20, SOFT, 400, anchor='middle')), slot)
                    for im, (_, _, label, detail) in zip(ims, items)], y, gap=50))
    return '\n'.join(out)


def bosses():
    compass = f'{REL130}/gallery-compass-2.png'
    strip = picture(compass, (430, 0, 1440, 130), scale=1)
    p, w, h = framed(strip, (W - strip.width - 28) // 2, TOP - 6)
    return p + '\n' + callouts([
        (compass, (1320, 38, 1390, 118), 'Still hidden', 'a "?" until you find it'),
        (compass, (857, 38, 927, 118), 'Found', 'its portrait, with a boss badge'),
        (DEFEATED, (482, 38, 552, 110), 'Defeated', 'the game\'s blue check'),
    ], TOP + h + 14, 2)


card('card-compass-bosses', 'Bosses on your compass',
     'Within a teleport statue\'s 300 m, the world map\'s own icon. Random worlds too.', bosses())


def supply():
    return callouts([
        (f'{REL130}/crate-2.png', (972, 38, 1042, 118), 'Bandit crate', 'from the game\'s own crate'),
        (f'{SUPPLY}/boussole-meteorite-155701.png', (930, 38, 1000, 118), 'Meteorite', 'from the game\'s own meteorite'),
    ], TOP + 20, 4)


card('card-supply-drops', 'Supply drops, told apart', 'The compass and the map show what really fell.', supply())


# 6. Craft time: a queue at a production line, the panel alone.
def craft():
    im = picture('scene-3b.png', (80, 380, 508, 604), scale=2)
    p, w, h = framed(im, (W - im.width - 28) // 2, TOP)
    return p


card('card-craft-time', 'Time left at a glance',
     'The whole queue counts down, and the ring glides between updates.', craft())


def beds():
    im = picture(f'{REL130}/gallery-beds-clear-1.png', (1586, 104, 1904, 196), scale=3)
    p, w, h = framed(im, (W - im.width - 28) // 2, TOP + 30)
    return p + '\n' + text(W // 2, TOP + 30 + h + 70, '15 Pals at this base, 7 of them never sleep: 8 beds are enough.',
                           26, INK, 500, anchor='middle')


card('card-bed-count', 'Beds that count right',
     'Insomnia and Dark Pals work through the night: the bed count leaves them out.', beds())


def collection():
    shot = '/home/pkseguin/Documents/palworld-mods/Palished/.local/collection-count-20261201/listing/inventory-listing-1.png'
    im = picture(shot, (1433, 704, 1716, 902), scale=2)
    p, w, h = framed(im, (W - im.width - 28) // 2, TOP - 6)
    return p + '\n' + text(W // 2, TOP + h + 40, 'Under the notes: Mimog, earned by catching Pals. All, Compact or Off.',
                           24, INK, 500, anchor='middle')


card('card-collection', 'Your collection, counted',
     'Every kind of effigy and the notes you found, out of all the world holds.', collection())


def settings():
    im = picture('settings-1.png', (556, 150, 1862, 690), fit_w=RIGHT - LEFT - 28, fit_h=BOTTOM - TOP - 28)
    p, w, h = framed(im, (W - im.width - 28) // 2, TOP)
    return p


card('card-settings', 'Every setting in the game\'s menu',
     'A Palished tab in Settings, Game Settings, with pictures where words are not enough.', settings())

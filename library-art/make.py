#!/usr/bin/env python3
"""Draws the Steam library artwork from the brand's shapes, colors and font.

Run: python3 library-art/make.py   (needs Pillow)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

HERE = Path(__file__).resolve().parent
FONT = HERE.parent / "brand/fonts/Montserrat-ExtraBold.otf"
SMOOTH = 3  # drawn this much larger, then shrunk

NIGHT, FELT, INK = "#10231f", "#1b3a34", "#0c1a17"
CREAM, CORAL, CORAL_DARK = "#f6ebd9", "#ff6b4a", "#d94e30"
GOLD, BLUE, PINK, GREEN, VIOLET = "#f2b84b", "#6fb7e9", "#f28cb1", "#6fd3a5", "#b7a0ee"
CROWD = [GOLD, CREAM, BLUE, PINK, GREEN, VIOLET]
LIFT = [0, 8, 1, 5, -2, 6]  # so the heads are not in a straight line


class Canvas:
    def __init__(self, width, height, color=None):
        self.size = (width, height)
        self.image = Image.new("RGBA", (width * SMOOTH, height * SMOOTH), color or (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def circle(self, x, y, r, color):
        self.draw.ellipse([v * SMOOTH for v in (x - r, y - r, x + r, y + r)], fill=color)

    def box(self, x, y, w, h, r, color):
        self.draw.rounded_rectangle([v * SMOOTH for v in (x, y, x + w, y + h)], r * SMOOTH, fill=color)

    def text(self, x, y, words, size):
        font = ImageFont.truetype(str(FONT), round(size * SMOOTH))
        self.draw.text((x * SMOOTH, y * SMOOTH), words, CREAM, font, anchor="ls")

    def glow(self, x, y, r, steps=4):
        """Flat rings of light, brightest in the middle."""
        for i in range(steps):
            mix = (i + 1) / steps
            shade = tuple(round(a + (b - a) * mix) for a, b in zip((16, 35, 31), (38, 80, 74)))
            self.circle(x, y, r * (1 - i / steps), shade)

    def couch(self, x, floor, unit, seats, first=0):
        """The logo's couch, `seats` wide, centered on x and standing on `floor`."""
        pitch = 28
        inner = seats * pitch + 2
        left = x - inner / 2 * unit
        u = unit
        top = floor - 86 * u
        for i in range(seats):
            who = (i + first) % len(CROWD)
            self.circle(left + (15 + i * pitch) * u, top + (23 - LIFT[who]) * u, 13 * u, CROWD[who])
        for leg in (10 * u, (inner - 18) * u):
            self.box(left + leg, top + 74 * u, 8 * u, 12 * u, 3 * u, CREAM)
        self.box(left, top + 31 * u, inner * u, 40 * u, 12 * u, CORAL)
        self.box(left + 4 * u, top + 56 * u, (inner - 8) * u, 22 * u, 6 * u, CORAL_DARK)
        for arm in (-13 * u, (inner - 10) * u):
            self.box(left + arm, top + 43 * u, 23 * u, 35 * u, 11 * u, CORAL)

    def save(self, name):
        self.image.resize(self.size, Image.LANCZOS).save(HERE / name, optimize=True)


def title(canvas, x, y, width):
    """Both words set to the same width, with y as the first baseline."""
    for word in ("Couch", "Quorum"):
        font = ImageFont.truetype(str(FONT), 1000)
        left, _, right, _ = font.getbbox(word, anchor="ls")
        size = 1000 * width / (right - left)
        if word == "Quorum":
            y += size * 0.93
        canvas.text(x - left * size / 1000, y, word, size)


def capsule():
    c = Canvas(600, 900, NIGHT)
    c.glow(300, 690, 620)
    c.box(0, 800, 600, 100, 0, INK)
    title(c, 60, 190, 480)
    c.couch(300, 836, 3.8, 4)
    c.save("capsule.png")


def wide():
    c = Canvas(920, 430, NIGHT)
    c.glow(680, 330, 560)
    c.box(0, 372, 920, 58, 0, INK)
    title(c, 48, 186, 372)
    c.couch(680, 394, 2.8, 4)
    c.save("wide.png")


def hero():
    # Steam lays the logo over the left 40%, so the couch keeps to the right.
    c = Canvas(3840, 1240, NIGHT)
    c.glow(2730, 900, 2700, 6)
    c.box(0, 1040, 3840, 200, 0, INK)
    c.couch(2730, 1100, 6.4, 10)
    c.save("hero.png")


def logo():
    c = Canvas(1000, 520)
    title(c, 20, 240, 940)
    c.save("logo.png")
    # Trim to the lettering: Steam scales the whole picture, margins included.
    image = Image.open(HERE / "logo.png")
    image.crop(image.getbbox()).save(HERE / "logo.png", optimize=True)


def icon():
    c = Canvas(256, 256)
    c.box(0, 0, 256, 256, 56, NIGHT)
    c.couch(128, 216, 1.95, 3)
    c.save("icon.png")


if __name__ == "__main__":
    for make in (capsule, wide, hero, logo, icon):
        make()

#!/usr/bin/env python3
"""Launcher and marketing art for CrankAttack.

Unlike CranKommand's fully procedural script, this one derives everything from
Kai's finished illustrations (CrankAttack-banner.png, CrankAttack-cover.png).
The banner's 2.256:1 ratio matches the Playdate launcher card's 350x155 almost
exactly, so the card is simply the whole banner downscaled.

Outputs are greyscale "L" PNGs; pdc dithers them to 1-bit at compile time.

Run from the CrankAttack project root:  python3 generate_cards.py
"""

import os

from PIL import Image, ImageOps

ROOT = os.path.dirname(os.path.abspath(__file__))
IMAGES = os.path.join(ROOT, "source", "images")
HIGHLIGHT = os.path.join(IMAGES, "card-highlighted")

BANNER = os.path.join(ROOT, "CrankAttack-banner.png")
COVER = os.path.join(ROOT, "CrankAttack-cover.png")

CARD_W, CARD_H = 350, 155
LAUNCH_W, LAUNCH_H = 400, 240
ICON = 32
HIGHLIGHT_FRAMES = 10


def crop_to_ratio(im, ratio):
    """Largest centred crop of `im` with the given w/h ratio."""
    w, h = im.size
    if w / h > ratio:
        cw = int(h * ratio)
        x = (w - cw) // 2
        return im.crop((x, 0, x + cw, h))
    ch = int(w / ratio)
    y = (h - ch) // 2
    return im.crop((0, y, 0 + w, y + ch))


def autocontrast_grey(im):
    """Greyscale with the full value range, so the 1-bit dither has both ends."""
    return ImageOps.autocontrast(im.convert("L"), cutoff=1)


def make_card(banner):
    """The launcher card: the full banner, downscaled.

    The ratios differ by under half a percent, so the centred crop trims almost
    nothing and the whole illustration survives.
    """
    card = autocontrast_grey(crop_to_ratio(banner, CARD_W / CARD_H)).resize(
        (CARD_W, CARD_H), Image.LANCZOS
    )
    card.save(os.path.join(IMAGES, "card.png"))
    ImageOps.invert(card).save(os.path.join(IMAGES, "card-pressed.png"))
    return card


def make_highlight_frames(banner):
    """A slow zoom pulse, sampled from the hi-res source each frame so the
    scaled frames lose no sharpness."""
    src = autocontrast_grey(crop_to_ratio(banner, CARD_W / CARD_H))
    w, h = src.size
    for i in range(HIGHLIGHT_FRAMES):
        # 0 -> 1 -> 0 triangle across the loop; max zoom trims 4% of the frame.
        t = 1 - abs((i / (HIGHLIGHT_FRAMES - 1)) * 2 - 1)
        trim = 0.04 * t
        box = (
            int(w * trim / 2),
            int(h * trim / 2),
            int(w * (1 - trim / 2)),
            int(h * (1 - trim / 2)),
        )
        frame = src.crop(box).resize((CARD_W, CARD_H), Image.LANCZOS)
        frame.save(os.path.join(HIGHLIGHT, f"{i + 1}.png"))

    with open(os.path.join(HIGHLIGHT, "animation.txt"), "w") as f:
        f.write("loopCount = 0\n")
        f.write("frames = " + ", ".join(str(i + 1) for i in range(HIGHLIGHT_FRAMES)) + "\n")


def make_launch_image(cover):
    """The 400x240 launch screen: the cover's central Playdate-with-screen
    region, which reads as 'the game is starting'."""
    w, h = cover.size
    # Centre on the console; the cover's title strip is cropped away.
    region = cover.crop((int(w * 0.10), int(h * 0.18), int(w * 0.90), int(h * 0.95)))
    img = autocontrast_grey(crop_to_ratio(region, LAUNCH_W / LAUNCH_H)).resize(
        (LAUNCH_W, LAUNCH_H), Image.LANCZOS
    )
    img.save(os.path.join(IMAGES, "launchImage.png"))
    return img


def make_icon(cover):
    """32x32 list icon: the horned skull from the cover's left edge. Compared
    against the eye-cluster and demon crops it is the only one whose silhouette
    still reads at this size."""
    w, h = cover.size
    region = cover.crop((int(w * 0.02), int(h * 0.60), int(w * 0.20), int(h * 0.80)))
    icon = autocontrast_grey(crop_to_ratio(region, 1.0)).resize((ICON, ICON), Image.LANCZOS)
    icon.save(os.path.join(IMAGES, "icon.png"))


def make_marketing(banner, card):
    """Root-level 3x assets for the itch page."""
    card_3x = autocontrast_grey(crop_to_ratio(banner, CARD_W / CARD_H)).resize(
        (CARD_W * 3, CARD_H * 3), Image.LANCZOS
    )
    card_3x.save(os.path.join(ROOT, "card_3x.png"))

    launch = Image.open(os.path.join(IMAGES, "launchImage.png"))
    launch.resize((LAUNCH_W * 3, LAUNCH_H * 3), Image.LANCZOS).save(
        os.path.join(ROOT, "launchImage_3x.png")
    )


def main():
    os.makedirs(HIGHLIGHT, exist_ok=True)

    banner = Image.open(BANNER)
    cover = Image.open(COVER)

    card = make_card(banner)
    make_highlight_frames(banner)
    make_launch_image(cover)
    make_icon(cover)
    make_marketing(banner, card)

    print("wrote", IMAGES)


if __name__ == "__main__":
    main()

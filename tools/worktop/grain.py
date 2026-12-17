#!/usr/bin/env python3
"""DR-41: makes the worktop's stone grain (the tiles in App/Assets.xcassets).

  tools/worktop/grain.py            writes the six tiles
  tools/worktop/grain.py --preview <folder>   also writes preview pictures on the page colours

Three layers of different sizes, so the eye finds no pattern that repeats:
  worktopGrain   fine grain, 512 px for 256 points (the 2x place); it has no shapes, so its repeat is not seen
  worktopFlecks  small flecks, 1280 px for 640 points (the 2x place): wider than the closed phone
  worktopVeins   soft clouds and thin veins, 1024 px for 1024 points (the 1x place): wider than the open phone
Each has a light and a dark picture: dark marks on the light page, light marks on the dark page. A tile holds only
black or white with a small alpha, so it takes the page's own colour at each time of day (D11). The largest alpha of
each is in `DEEPEST`; `AppTests/PlaceTests.swift` reads the tiles themselves and checks the words on the page against
the darkest and the lightest stone they can make.

The noise is periodic (shaped in the frequency plane), so a tile repeats with no seam. The seed is fixed: the same
tiles each run. Needs numpy; no other library (the PNG is written here).
"""
import json
import struct
import sys
import zlib
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "App/Assets.xcassets"
SEED = 20261214
# The largest alpha of a mark in each tile, light page and dark page. A box's edge on the light page is about 0.07.
DEEPEST = {
    "worktopGrain": {"light": 0.05, "dark": 0.036},
    "worktopFlecks": {"light": 0.10, "dark": 0.08},
    "worktopVeins": {"light": 0.07, "dark": 0.055},
}
LEVELS = 24


def field(rng, size, power=None, band=None):
    """Periodic noise with a standard deviation of 1."""
    spectrum = np.fft.fft2(rng.standard_normal((size, size)))
    fx = np.fft.fftfreq(size)[:, None]
    fy = np.fft.fftfreq(size)[None, :]
    radius = np.hypot(fx, fy)
    radius[0, 0] = 1
    if power is not None:
        shape = radius ** (-power)
    else:
        low, high = band
        shape = np.exp(-(((radius - (low + high) / 2) / ((high - low) / 2)) ** 2))
    shape[0, 0] = 0
    out = np.real(np.fft.ifft2(spectrum * shape))
    return out / out.std()


def smoothstep(low, high, value):
    part = np.clip((value - low) / (high - low), 0, 1)
    return part * part * (3 - 2 * part)


def grain(rng, size=512):
    """Fine grain. Minus is a dark mark, plus a light one; 1 is the deepest."""
    return np.clip(0.42 * field(rng, size, band=(0.16, 0.42)), -1, 1)


def flecks(rng, size=1280):
    """Small flecks, most of them dark, a few pale. The bands are in cycles a pixel: a fleck is 2 to 4 points."""
    spots = field(rng, size, band=(0.05, 0.10))
    small = field(rng, size, band=(0.09, 0.17))
    marks = -1.0 * smoothstep(2.3, 3.0, spots)        # a few dark flecks
    marks -= 0.5 * smoothstep(2.5, 3.1, small)        # more, smaller ones
    marks += 0.60 * smoothstep(2.5, 3.0, -spots)      # a few pale ones
    return np.clip(marks, -1, 1)


def veins(rng, size=1024):
    """Soft clouds and thin veins that fade in and out."""
    cloud = field(rng, size, power=1.9)
    marks = 0.28 * cloud
    # A vein is where slow noise goes through zero: a long line with no start and no end in the tile. Very slow noise
    # gives long, calm lines, as in marble; faster noise gives short curls, which look like a hair on the screen.
    for power, strength, width in ((3.3, 0.62, 1.5), (3.1, 0.36, 1.1)):
        line = field(rng, size, power=power)
        slope = np.hypot((np.roll(line, -1, 0) - np.roll(line, 1, 0)) / 2, (np.roll(line, -1, 1) - np.roll(line, 1, 1)) / 2)
        # About how many pixels to the line. Where the noise is flat there is no clean line: no vein there.
        far = line / np.maximum(slope, 1e-9)
        clean = smoothstep(0.35, 0.9, slope / np.median(slope))
        fade = smoothstep(-0.3, 1.0, field(rng, size, power=2.4)) * clean
        wide = width * (1 + 0.45 * np.clip(field(rng, size, power=2.2), -1.5, 1.5))
        marks -= strength * np.exp(-((far / wide) ** 2)) * fade
        marks -= 0.3 * strength * np.exp(-((far / (wide * 4.5)) ** 2)) * fade      # its soft edge
    return np.clip(marks, -1, 1)


def png(marks, deepest):
    """An indexed PNG: black or white, with alpha up to `deepest`."""
    height, width = marks.shape
    index = np.rint(marks * LEVELS).astype(np.int16) + LEVELS
    palette = b"".join(bytes([0, 0, 0]) if level < 0 else bytes([255, 255, 255]) for level in range(-LEVELS, LEVELS + 1))
    alpha = bytes(round(abs(level) / LEVELS * deepest * 255) for level in range(-LEVELS, LEVELS + 1))
    rows = b"".join(b"\x00" + index[y].astype(np.uint8).tobytes() for y in range(height))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 3, 0, 0, 0))
            + chunk(b"PLTE", palette) + chunk(b"tRNS", alpha) + chunk(b"IDAT", zlib.compress(rows, 9))
            + chunk(b"IEND", b""))


def write(name, marks, scale):
    folder = ASSETS / f"{name}.imageset"
    folder.mkdir(exist_ok=True)
    files = {"light": f"{name}.png", "dark": f"{name}-dark.png"}
    (folder / files["light"]).write_bytes(png(marks, DEEPEST[name]["light"]))
    # The dark page takes the same stone with its marks turned over: pale veins and flecks.
    (folder / files["dark"]).write_bytes(png(-marks, DEEPEST[name]["dark"]))
    images = []
    for look, file in files.items():
        image = {"idiom": "universal", "scale": scale, "filename": file}
        if look == "dark":
            image["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
        images.append(image)
    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")
    return {look: (folder / file).stat().st_size for look, file in files.items()}


def preview(folder, fine, dots, soft):
    """The tiles on the page colours, 2 pixels a point, 382 x 400 points: to look at before a build."""
    pages = {"light-midday": ((0xF4, 0xF5, 0xFA), "light"), "dark-evening": ((0x1C, 0x1A, 0x17), "dark"),
             "dark-morning": ((0x17, 0x30, 0x4C), "dark")}
    width, height = 764, 800
    ys, xs = np.mgrid[0:height, 0:width]
    # The veins have 1 pixel a point: each one covers 2 x 2 here.
    layers = [("worktopVeins", soft[(ys // 2) % soft.shape[0], (xs // 2) % soft.shape[1]]),
              ("worktopFlecks", dots[ys % dots.shape[0], xs % dots.shape[1]]),
              ("worktopGrain", fine[ys % fine.shape[0], xs % fine.shape[1]])]
    for name, (colour, look) in pages.items():
        sign = 1 if look == "light" else -1
        out = np.empty((height, width, 3))
        for channel in range(3):
            page = np.full((height, width), colour[channel] / 255)
            for tile, marks in layers:
                level = np.rint(sign * marks * LEVELS) / LEVELS
                a = np.abs(level) * DEEPEST[tile][look]
                page = page * (1 - a) + (level > 0) * a
            out[..., channel] = page
        # A box and its words' place, to judge the grain against them.
        box = (1.0, 1.0, 1.0) if look == "light" else ((0x28 / 255, 0x24 / 255, 0x1F / 255) if "evening" in name
                                                      else (0x1F / 255, 0x3B / 255, 0x59 / 255))
        out[300:560, 32:732] = box
        data = (np.clip(out, 0, 1) * 255).astype(np.uint8)
        rows = b"".join(b"\x00" + data[y].tobytes() for y in range(height))

        def chunk(kind, body):
            return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

        Path(folder).mkdir(parents=True, exist_ok=True)
        (Path(folder) / f"worktop-{name}.png").write_bytes(
            b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(rows, 6)) + chunk(b"IEND", b""))


def main():
    rng = np.random.default_rng(SEED)
    fine = grain(rng)
    dots = flecks(rng)
    soft = veins(rng)
    sizes = {"worktopGrain": write("worktopGrain", fine, "2x"), "worktopFlecks": write("worktopFlecks", dots, "2x"),
             "worktopVeins": write("worktopVeins", soft, "1x")}
    for name, marks in (("worktopGrain", fine), ("worktopFlecks", dots), ("worktopVeins", soft)):
        print(f"{name}: deepest dark mark {-marks.min():.2f}, light mark {marks.max():.2f} of 1")
    for name, found in sizes.items():
        print(f"{name}: " + ", ".join(f"{look} {size // 1024} KB" for look, size in found.items()))
    if len(sys.argv) == 3 and sys.argv[1] == "--preview":
        preview(sys.argv[2], fine, dots, soft)
        print(f"preview: {sys.argv[2]}")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Generate the dither test panel as a grayscale PNG, offline.

WHY THIS EXISTS
---------------
On the device, QML Canvas `putImageData` is a silent no-op: it returns success, throws
nothing, and never marks the item dirty, so the e-ink panel is never told to update that
region. Its output only ever appeared when a ScreenModeItem's mode-application happened
to refresh the panel over it (see LOG.md 2026-07-09). `fillRect` is unaffected.

Floyd-Steinberg is inherently sequential per pixel, so re-expressing it as fillRect calls
would mean ~500k draw calls. Instead we compute the exact pixels here (milliseconds) and
ship a PNG the scene displays with a plain `Image`. Same experiment, no broken API, and no
3.5s of per-pixel JavaScript freezing the render thread on the tablet.

Output: three vertical panels of the SAME top-to-bottom gray gradient, quantized to N
levels three ways -- flat (hard banding), ordered Bayer 4x4 (stable cross-hatch), and
Floyd-Steinberg error diffusion (smoothest). Compare at ~40cm.

Pure stdlib (zlib + struct); no PIL. Usage:
    python3 scripts/gen-dither-png.py [-o OUT] [-W 954] [-H 1600] [-n 4]
"""
import argparse
import struct
import zlib

BAYER4 = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def quantize(v: float, n: int) -> float:
    """Snap v in [0,1] to the nearest of n evenly spaced levels."""
    step = n - 1
    return round(v * step) / step


def build(width: int, height: int, levels: int) -> list[bytearray]:
    third = width // 3
    rows: list[bytearray] = []

    # Floyd-Steinberg needs a rolling error buffer across rows, for its panel only.
    fs_w = width - 2 * third
    err_next = [0.0] * fs_w

    for y in range(height):
        v = y / (height - 1) if height > 1 else 0.0
        row = bytearray(width)

        # panel 1: flat quantization -> hard bands
        flat = int(round(quantize(v, levels) * 255))
        for x in range(third):
            row[x] = flat

        # panel 2: ordered Bayer 4x4 -> stable cross-hatch, refresh-safe
        s = v * (levels - 1)
        base = int(s)
        frac = s - base
        for x in range(third, 2 * third):
            t = (BAYER4[y & 3][x & 3] + 0.5) / 16.0
            lvl = base + 1 if frac > t else base
            row[x] = int(round((lvl / (levels - 1)) * 255))

        # panel 3: Floyd-Steinberg error diffusion -> smoothest, not refresh-stable
        err_cur, err_next = err_next, [0.0] * fs_w
        for i in range(fs_w):
            old = v + err_cur[i]
            new = quantize(min(1.0, max(0.0, old)), levels)
            e = old - new
            row[2 * third + i] = int(round(new * 255))
            if i + 1 < fs_w:
                err_cur[i + 1] += e * 7 / 16
                err_next[i + 1] += e * 1 / 16
            if i > 0:
                err_next[i - 1] += e * 3 / 16
            err_next[i] += e * 5 / 16

        rows.append(row)

    return rows


def write_png(path: str, rows: list[bytearray], width: int, height: int) -> None:
    raw = bytearray()
    for row in rows:
        raw.append(0)  # filter type 0 (None)
        raw.extend(row)

    def chunk(tag: bytes, data: bytes) -> bytes:
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    # bit depth 8, color type 0 (grayscale)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
        + chunk(b"IEND", b"")
    )
    with open(path, "wb") as f:
        f.write(png)


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("-o", "--out", default="playground/assets/dither.png")
    ap.add_argument("-W", "--width", type=int, default=954)
    ap.add_argument("-H", "--height", type=int, default=1600)
    ap.add_argument("-n", "--levels", type=int, default=4)
    args = ap.parse_args()

    rows = build(args.width, args.height, args.levels)
    write_png(args.out, rows, args.width, args.height)
    print(f">> wrote {args.out}  {args.width}x{args.height}  {args.levels} levels")


if __name__ == "__main__":
    main()

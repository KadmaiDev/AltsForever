"""Draws media/fade.tga: a mask that fades art out towards its edges (the class backdrop on
the character window's Character page, so it blends into the copper rather than sitting on
it as a box; owner 2026-12-02). Opaque in the middle, clear at every edge, with a smooth
ramp over the outer FADE of each side. Grey levels and alpha alike, so it masks whichever
channel the game reads.

    python tools/make_fade_mask.py

Written as uncompressed 32-bit TGA with a bottom-left origin, like the other media files.
"""
import struct

SIZE = 128   # square, a power of two
FADE = 0.22  # share of each side given to the fade


def ramp(t):
    """0 at the edge to 1 at FADE in, eased (smoothstep)."""
    t = max(0.0, min(1.0, t / FADE))
    return t * t * (3 - 2 * t)


def write_mask(path):
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 8)
    rows = []
    for y in range(SIZE - 1, -1, -1):  # bottom row first
        v = (y + 0.5) / SIZE
        for x in range(SIZE):
            u = (x + 0.5) / SIZE
            a = int(round(255 * ramp(min(u, 1 - u)) * ramp(min(v, 1 - v))))
            rows.append(struct.pack("BBBB", a, a, a, a))
    with open(path, "wb") as f:
        f.write(header + b"".join(rows))


if __name__ == "__main__":
    write_mask("media/fade.tga")
    print("ok")

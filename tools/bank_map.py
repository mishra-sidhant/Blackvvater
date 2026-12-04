"""Rebuild the two demo basins and starting water footprint from the marsh landscape."""
from pathlib import Path

import numpy as np
from PIL import Image


def smooth(lo, hi, value):
    t = np.clip((value - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


def main():
    art = Path(__file__).resolve().parents[1] / "demo" / "art"
    original = np.array(Image.open(art / "basin.png").convert("RGBA"))
    n = original.shape[0]
    axis = ((np.arange(n) + 0.5) / n - 0.5) * 48
    x, z = np.meshgrid(axis, axis)
    rest = (original[:, :, 0].astype(float) * 256 + original[:, :, 1]) / 65535 * 1.6 - 0.5
    pond = np.hypot((x + 1.30) / 1.37, (z + 0.05 + 0.09 * np.sin(2.6*x)) / 1.02)
    hollow = np.hypot((x - 1.11) / 1.10, (z - 0.03 - 0.10 * np.sin(3*x)) / 0.70)
    hummocks = 0.009*np.sin(4*x + 2.3*z) + 0.006*np.cos(3.2*z - x)
    floor = 0.045 + hummocks + 0.023*smooth(0.3, 1.5, np.abs(z))
    # Small headlands and root pockets break up the perimeter away from the sill.
    fringe = smooth(0.40, 0.85, pond) * (1 - smooth(-0.85, -0.25, x))
    irregular = 0.07*np.sin(5.0*z + 2.7*x) + 0.045*np.sin(9.3*x - 4.8*z)
    floor -= 0.235 * (1 - smooth(0.30, 1.06, pond + irregular*fringe))
    floor -= 0.194 * (1 - smooth(0.33, 1.06, hollow))
    blend = 1 - smooth(0.72, 1.0, np.hypot(x/5.0, z/4.0))
    height = np.uint16(np.rint(np.clip((rest*(1-blend) + floor*blend + 0.5)/1.6, 0, 1)*65535))
    original[:, :, 0] = height >> 8
    original[:, :, 1] = height & 255
    Image.fromarray(original).save(art / "bank_bed.png")
    Image.fromarray(np.uint8(pond < 1.12) * 255).save(art / "bank_water.png")


if __name__ == "__main__":
    main()

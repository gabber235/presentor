"""The two tiles the ocean shader reads: a patch of waves and a patch of paper."""

import sys

import numpy as np
from PIL import Image

SIZE = 512


def waves(seed=11):
    """Slope across, slope along and height of a wind sea that repeats.

    Only waves of 5 to 22 to a tile are in it, so the shader can lay several
    sizes over each other and leave out the ones too small for a pixel.
    """
    rng = np.random.default_rng(seed)
    f = np.fft.fftfreq(SIZE, 1 / SIZE)
    kx, ky = np.meshgrid(f, f)
    k = np.hypot(kx, ky)
    k[0, 0] = 1
    energy = np.exp(-(5.5 / k) ** 6 - (k / 17) ** 6) / k**3.2
    energy *= .10 + np.maximum(kx / k, 0) ** 4
    energy[0, 0] = 0
    height = np.fft.ifft2((rng.normal(size=k.shape) + 1j * rng.normal(size=k.shape)) * np.sqrt(energy)).real
    height = height / height.std()
    sharp = np.fft.fft2(height + .17 * height**2)
    across, along = (np.fft.ifft2(1j * a * sharp).real for a in (kx, ky))
    sharp[0, 0] = 0
    level = np.fft.ifft2(sharp).real
    size = np.hypot(across, along).std() * 8
    out = np.stack([across / size, along / size, level / 8], 2) + .5
    return np.clip(out, 0, 1)


def tile(cells, rng):
    f = np.fft.fftfreq(SIZE, 1 / SIZE)
    kx, ky = np.meshgrid(f, f)
    k = np.hypot(kx, ky)
    band = np.exp(-(np.log((k + 1e-6) / cells) / .55) ** 2)
    noise = np.fft.ifft2(np.fft.fft2(rng.normal(size=k.shape)) * band).real
    return noise / noise.std()


def paper(seed=4):
    """Fibres, the tooth a pencil catches on, and slow clouds."""
    rng = np.random.default_rng(seed)
    fibres = np.zeros((SIZE, SIZE))
    for _ in range(2600):
        x, y, a = rng.random(3) * (1, 1, np.pi)
        bend, reach = rng.normal() * .06, rng.integers(14, 46)
        t = np.arange(reach)
        px = (x * SIZE + np.cumsum(np.cos(a + bend * t))).astype(int) % SIZE
        py = (y * SIZE + np.cumsum(np.sin(a + bend * t))).astype(int) % SIZE
        fibres[py, px] += rng.normal()
    fibres = np.fft.ifft2(np.fft.fft2(fibres) * np.exp(-(np.fft.fftfreq(SIZE)[:, None] ** 2 + np.fft.fftfreq(SIZE)[None] ** 2) * 14)).real
    fibres = fibres / fibres.std() * .5 + tile(70, rng) * .45 + tile(24, rng) * .35
    tooth = tile(95, rng) * .8 + tile(40, rng) * .5
    cloud = tile(2.5, rng) * .9 + tile(6, rng) * .5 + tile(14, rng) * .25
    return np.clip(np.stack([fibres, tooth, cloud], 2) * .19 + .5, 0, 1)


def graphite():
    """Where a pencil leaves its mark: on the tops of the paper."""
    rng = np.random.default_rng(21)
    tooth = tile(120, rng) * .8 + tile(52, rng) * .6 + tile(12, rng) * .25
    mark = np.clip(tooth * .42 + .74, 0, 1)
    out = np.full((SIZE, SIZE, 4), 255.0)
    out[..., 3] = mark * 255
    return out


if __name__ == "__main__":
    Image.fromarray(graphite().round().astype(np.uint8)).resize((256, 256), Image.LANCZOS).save(f"{sys.argv[1]}/graphite.png", optimize=True)
    for name, picture in (("waves", waves()), ("paper", paper())):
        Image.fromarray((picture * 255).round().astype(np.uint8)).save(f"{sys.argv[1]}/{name}.png", optimize=True)

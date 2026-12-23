# Fractal types and calculation methods

## Fractal types

Both fractal types iterate the same formula

```
Z(n+1) = Z(n)² + C
```

until |Z| exceeds the bailout radius (default 1e10) or the maximum number of iterations is reached. They differ in which value is taken from the image point and which value is constant.

| | Mandelbrot set | Julia set |
|---|---|---|
| Start value Z(0) | 0 | image point |
| Constant C | image point | Julia point (parameter) |
| Derivative used for distance and 3D shading | dZ/dC, start value 0 | dZ/dZ(0), start value 1 |
| Default area | -2.25 … 0.75, -1.5 … 1.5 | -1.5 … 1.5, -1.5 … 1.5 |
| Perturbation | yes | no |

The Julia point is set in the group **Juliaset point** (real and imaginary part). Every point C of the Mandelbrot set produces a connected Julia set, points outside produce a Cantor dust. Interesting Julia points are near the boundary of the Mandelbrot set.

### Selecting a Julia set from the Mandelbrot set

While a Mandelbrot set is shown, press the **J** button in the group *Actions* (or the key **J**) to enter the Julia set selection mode. While the mouse is moved over the Mandelbrot set, a preview of the Julia set at the mouse position and the corresponding Julia point (real and imaginary part) are shown in the control view. They replace the fractal parameters while the mode is active. A click replaces the Mandelbrot set by this Julia set, calculates it and leaves the selection mode. Pressing **J** again leaves the mode without changing the fractal.

The Julia set takes over the limits, color and lightning parameters of the Mandelbrot set. The preview is always calculated in Double precision with at most 1000 iterations.

### Results of the iteration

For each pixel the iteration delivers:

- **Smooth iteration count**: iteration count plus a fractional part, which avoids visible color bands
- **Exterior distance**: estimated distance of the point to the set, in pixels (logarithmic)
- **Normal vector**: direction Z / Z' of the last iteration, used for 3D shading
- **Stripe average** and **filament strength**, if stripes or filaments are enabled
- For points inside the set: the **period** of the attracting cycle, its **multiplier |λ|** and the **interior distance**, if an interior mode is enabled

All coloring is based on these values. Color, light and shading parameters can therefore be changed without recalculating the image.

### Interior modes

The interior of the Mandelbrot set consists of points whose orbit converges to an attracting cycle. Without special handling these points iterate until the iteration limit, which is the most expensive case. The **Inside** setting selects how they are detected and colored:

| Mode | Detection | Coloring |
|---|---|---|
| Default color | none | default color of the coloring |
| Fast orbits | simple periodicity check (orbit length up to 20), no verification | default color. Only speeds up the calculation |
| Orbits | ring buffer with the last *orbit length* values, period candidates verified with Newton's method | by period (10 color palette), darker for slow convergence |
| Brent | Brent's cycle detection (any period), verified with Newton's method | by period, darker for slow convergence |
| Brent λ | as Brent | by period, brightness from the multiplier \|λ\| of the cycle |
| Distance | as Brent | interior distance, mapped to the current coloring |

The verification refines the cycle point with Newton's method and checks that the cycle is attracting (|λ| < 1). Points that are not detected until the iteration limit get a final search for short periods.

## Precision and render strategy

The required precision depends on how small a pixel is compared to the coordinates:

```
required bits = |exponent(image size)| + log2(resolution) + 8 safety bits
```

The required bits and the resulting render strategy are shown in **Fractal dimensions → Rendering**.

| Strategy | Required bits | Calculation |
|---|---|---|
| double | ≤ 53 | absolute coordinates in Double |
| perturbation | ≤ 1022 | reference orbit with arbitrary precision, pixel deltas in Double range |
| arbitrary | > 1022 | everything with arbitrary precision (MPFR) |

Independent of the strategy, Metal can calculate absolute coordinates up to 48 bits (Metal64 double-float).

| Zoom level (pixel distance, 1000 px) | Typical method |
|---|---|
| down to about 1e-12 | Metal |
| about 1e-12 … 1e-300 | Metal perturbation |
| below about 1e-300 | arbitrary precision on the CPU |

## Calculation methods

The method is selected in **Resolution → Method**. The default **automatic** selects the fastest method that is precise enough. The method actually used is shown in the status bar.

| Method | Mandelbrot | Julia | Precision | Hardware |
|---|---|---|---|---|
| sequential | ✓ | ✓ | Double or arbitrary precision | 1 CPU core |
| parallel | ✓ | ✓ | Double or arbitrary precision | all CPU cores |
| sequentialPerturbation | ✓ | | perturbation | 1 CPU core |
| parallelPerturbation | ✓ | | perturbation | all CPU cores |
| metalcompute | ✓ | ✓ | up to 48 bits | GPU |
| metalPerturbation | ✓ | | perturbation | GPU |

### Automatic selection

1. **Metal**, if 48 bits are sufficient.
2. **Metal perturbation**, if the deltas fit into Double's exponent range, the fractal is a Mandelbrot set and the interior mode is *Default color* or *Fast orbits*.
3. **Parallel** in Double, if 53 bits are sufficient.
4. **Parallel perturbation**, if the deltas fit into Double's exponent range (Mandelbrot set).
5. **Parallel** with arbitrary precision.

If a method is selected explicitly and it is not precise enough for the current area (Metal beyond 48 bits, perturbation beyond Double's exponent range), the calculation stops with an error message and the current image is kept.

### Sequential and parallel

The standard iteration on the CPU. The data type follows the required precision: Double up to 53 bits, arbitrary precision (MPFR) above. *Parallel* splits the image into chunks that are calculated concurrently. The number of cores and the oversubscription (chunks per core) are set in the settings.

Arbitrary precision is much slower than Double. Below the Metal64 limit it is only used if perturbation is not possible (Julia sets, or pixel distances below about 1e-300).

### Perturbation

At deep zoom levels all pixels of an image are extremely close to each other. Perturbation calculates only one **reference orbit** Z_ref with arbitrary precision, at the image center. For every pixel only the small difference δz to the reference orbit is iterated:

```
δz(n+1) = (2·Z_ref(n) + δz(n))·δz(n) + δc,      Z = Z_ref + δz
```

δc is the distance of the pixel to the reference point. The deltas only need Double precision, but a larger exponent range than the coordinates.

- **Series approximation (SA)**: the first iterations are replaced by a cubic series in δc. The series stays valid as long as the higher terms are small compared to the linear term, for the farthest pixel of the image. This can skip thousands of iterations. It can be switched off in the settings.
- **Rebasing**: if |Z| becomes smaller than |δz|, or the reference orbit escapes, the pixel continues with δz = Z at the start of the reference orbit. This avoids the typical perturbation glitches without a second calculation pass.

Perturbation is available for the Mandelbrot set only.

### Metal

The GPU has no native double precision. **Metal64** emulates it with two floats per value (double-float, 48 bit mantissa). The exponent range is that of float (about 1e-38), which is sufficient for absolute coordinates: at the 48 bit limit pixel distances are around 1e-12.

All interior modes are supported.

### Metal perturbation

The reference orbit and the series approximation are calculated on the CPU, the pixels on the GPU. The deltas δz, δc and the derivative use the type **c64e**: a complex double-float mantissa with a shared integer exponent. They are not limited by the float exponent range. Rebasing works as on the CPU.

Only the interior modes *Default color* and *Fast orbits* are supported. The other modes verify cycles with Newton's method on the full value of C, which can't be represented on the GPU at these zoom levels. For these modes the automatic selection uses parallel perturbation on the CPU.

### Progress and cancellation

CPU methods report their progress. The progress is shown if a calculation takes longer than 0.5 s. Metal calculations report their progress only at the end. All calculations can be cancelled with the **Stop** button.

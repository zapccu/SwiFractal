# Parameters

The control panel on the right side of the window contains all parameters of the current fractal. Parameters that are stored with a fractal (dimensions, iterations, coloring, light) are part of the JSON export and the undo history. Changes of color, light and shading parameters only redraw the image. Changes of dimensions, iterations and some interior settings require a new calculation with **Draw**.

- [Actions](#actions)
- [Resolution and method](#resolution-and-method)
- [Fractal dimensions](#fractal-dimensions)
- [Iteration control](#iteration-control)
- [Coloring](#coloring)
- [Color changing: compression, cycles, scale, offset](#color-changing-compression-cycles-scale-offset)
- [Stripes and steps](#stripes-and-steps)
- [Light and shading](#light-and-shading)
- [Settings](#settings)

## Actions

| Button | Function |
|---|---|
| Apply | Apply the dimensions entered in the fields *Left*, *Bottom*, *Size X*, *Size Y* |
| Undo | Go back to the previous parameter version |
| Reset | Reset the fractal to its default parameters |
| Draw | Calculate and draw the image |
| Stop | Cancel the running calculation |

**Zooming:** drag a rectangle in the image. A notification *Area selected* appears, click **Apply** to zoom into the area.

**Export and import:** **File ▸ Export Parameters…** and **File ▸ Import Parameters…** save or load all parameters of the fractal as JSON file.

**Presets:** at the top of the window, select a fractal type and a preset. *Fit to* defines whether the preset area is adjusted to the image size or the image to the area of the preset.

## Resolution and method

| Parameter | Description |
|---|---|
| Width, height | Image size in pixels (100 … 8192). Use the stepper or enter a value and press Return. *Link width and height* keeps the aspect ratio |
| Spherical | Displays the image projected onto a sphere |
| Width, height | Image size in pixels (100 … 4096). *Link width and height* keeps the aspect ratio |
| Spherical | Displays the image projected onto a sphere. **File ▸ Export Image…** then exports the sphere on the background color from the settings |
| Method | Calculation method, see [calculation methods](FractalTypesAndMethods.md#calculation-methods). Keep *automatic* unless you want to compare methods |

## Fractal dimensions

| Parameter | Description |
|---|---|
| Left, Bottom | Lower left corner of the area (real and imaginary part). Values are entered with arbitrary precision |
| Size X, Size Y | Width and height of the area |
| Sampling | Oversampling factor 1 … 3. With 2, each pixel is calculated from 2×2 points (anti-aliasing). Calculation time grows with the square of the factor |
| Rendering | Render strategy, precision of the parameters and required precision in bits (display only) |

For Julia sets the group **Juliaset point** contains the real and imaginary part of the constant C.

## Iteration control

| Parameter | Description |
|---|---|
| Iterations | Maximum number of iterations (200 … 8192, steps of 50). Points that don't escape until this limit are treated as inside the set |
| Auto iterations | Sets the iterations depending on the zoom factor: 200 + 200 · log10(zoom factor) |

More iterations show more details near the boundary, but take longer. Deep zooms typically need several thousand iterations. If the image shows large areas in the inside color near the boundary, increase the iterations.

## Coloring

| Parameter | Description |
|---|---|
| Coloring | Color table or calculated coloring. Tables are smooth gradients, sine tables or LCH tables. Cosine colorings calculate the color from a formula |
| Mode | What the color is based on: *iterations*, *distance*, *steps* or *stripes* |
| Inside | Detection and coloring of the inside of the Mandelbrot set, see [interior modes](FractalTypesAndMethods.md#interior-modes) |
| Orbitlength | Length of the orbit buffer for *Orbits* and *Fast orbits* (10 … 20). Periods up to this length are detected |
| Outside | Shading of the outside: *simple* (none), *simple3d*, *blinnPhong* (3D light, see [light and shading](#light-and-shading)), *filaments* |
| Mapping | Only for mode *iterations*: how the iteration count is mapped to the palette |

Changing *Inside* from *Default color* or *Fast orbits* to one of the other modes requires orbit data. If the current result doesn't contain them, SwiFractal asks to recalculate.

### Modes

| Mode | Description |
|---|---|
| iterations | Color from the smooth iteration count, mapped according to *Mapping* |
| distance | Color from the iteration count (as *interpolated*), darkened near the boundary according to the exterior distance. Emphasizes fine filaments |
| steps | Color bands with 3D-like steps, see [stripes and steps](#stripes-and-steps) |
| stripes | Stripe average coloring, see [stripes and steps](#stripes-and-steps) |

### Mapping

| Mapping | Description | Uses color changing parameters |
|---|---|---|
| linear | Iteration count / maximum iterations. The palette is passed once over the whole iteration range (tables with different first and last color forth and back). Integer iteration count, so color bands are visible | no |
| interpolated | Smooth iteration count after compression and color cycling, colors interpolated | yes |
| hue | Rainbow colors (fully saturated hue circle) instead of the coloring, otherwise like *interpolated* | yes |
| huedyn | Dynamic hue: the iteration range of the current image is spread over the hues red … violet. Adapts to every zoom level. Independent of the coloring | compression only |
| histogram | Colors distributed according to the frequency of the iteration counts in the image. Every color is used by about the same number of pixels | no |
| inverseHistogram | As histogram, palette reversed | no |

## Color changing: compression, cycles, scale, offset

These four parameters control how fast the colors change with the iteration count. They apply to the mappings *interpolated* and *hue* and to the modes *distance*, *steps* and *stripes*.

The color of a pixel is calculated in three steps:

```
1. compressed = iterations ^ (1 / Compression)
2. position   = compressed · Scale / √Cycles + Offset
3. color      = palette at the fractional part of position
```

Each time *position* increases by 1, the palette is passed through once. The number of palette passes between two iteration counts n1 and n2 is therefore

```
passes = (n2^(1/Compression) − n1^(1/Compression)) · Scale / √Cycles
```

For color tables whose first and last color differ, one pass goes through the palette and back, so there are no hard edges.

### Compression (1 … 4)

Compression takes the n-th root of the iteration count. Near the boundary of the set the iteration count rises steeply, so without compression the colors change faster and faster until they turn into noise. Compression slows down the color change for high iteration counts and much less for low ones.

| Compression | Iterations 10 → 100 | Iterations 100 → 1000 | Iterations 1000 → 10000 |
|---|---|---|---|
| 1 (off) | 90 passes | 900 passes | 9000 passes |
| 2 (square root) | 6.8 passes | 21.6 passes | 68.4 passes |
| 3 (cube root) | 2.5 passes | 5.4 passes | 11.5 passes |
| 4 (4th root) | 1.4 passes | 2.5 passes | 4.4 passes |

(Scale 1, Cycles 1)

- **1**: only useful with small *Scale* values or few iterations
- **2**: good default for most images
- **3, 4**: deep zooms with thousands of iterations, wide color areas

### Cycles (1 … 200)

Cycles stretches the palette: the palette is passed once per √Cycles compressed iteration units. Cycles = 100 makes the colors change 10 times slower than Cycles = 1. Cycles acts on the whole image evenly, compression acts mostly on high iteration counts.

### Scale (0 … 50)

Scale multiplies the speed of the color change. It acts like the inverse of √Cycles, with a larger range.

| Scale | Effect |
|---|---|
| 0.01 … 0.1 | Very slow color change. Wide color areas, glow around the set. Useful for deep zooms with rapidly changing iteration counts |
| 0.1 … 1 | Moderate color change |
| 2 … 20 | Ring structures. Details near the boundary become more visible |
| 20 … 50 | Very fast color change, moiré effects and 3D-like looks |

### Offset (0 … 1)

Offset shifts the palette without changing the speed of the color change. It is measured in palette passes and is independent of Cycles and Scale: 0.5 shifts the colors by half a palette, 1 is a full pass and looks like 0.

### Recommendations

1. Start with Compression 2, Cycles 1, Scale 1, Offset 0 and mapping *interpolated*.
2. If the colors turn into noise near the boundary, increase Compression or reduce Scale.
3. If the image looks too uniform, increase Scale or reduce Cycles.
4. Use Offset to move a specific color to an interesting structure.

## Stripes and steps

| Parameter | Description |
|---|---|
| Stripes (0 … 32) | Density of the stripes. The stripe value is sin(Stripes · arg(Z)), averaged over the iterations. Setting a value > 0 switches the mode to *stripes* and the outside to *blinnPhong* |
| Steps (0 … 100) | Number of color steps per palette pass. Each step is divided into 8 minor steps. Setting a value > 0 switches the mode to *steps* and the outside to *blinnPhong* |

The stripe average is calculated during the iteration. After switching stripes on or changing the stripe density, SwiFractal asks to recalculate the image. Steps are applied when drawing, no recalculation is needed.

Stripes and steps change the brightness, not the color. They are faded out within about 3 image pixels of the boundary of the set, independent of the oversampling.

## Light and shading

3D shading uses the normal vector of the iteration to simulate a surface lit from a light source. It needs a blending mode other than *none*: when the outside is set to a 3D mode, the blending mode is set to *multiply* automatically.

### Shading

| Parameter | Description |
|---|---|
| Angle (0 … 360°) | Direction of the light source in the image plane |
| Elevation (0 … 90°) | Height of the light source above the image plane. 90° lights from straight above |

### Light

| Parameter | Description |
|---|---|
| Opacity (0 … 1) | Strength of the shading effect. 0 = no shading, 1 = full shading |
| Ambient (0 … 1) | Base brightness that every point receives (Blinn-Phong) |
| Diffuse (0 … 1) | Brightness from the angle between surface and light (Blinn-Phong) |
| Specular (0 … 1) | Strength of the highlights (Blinn-Phong) |
| Shininess (1 … 30) | Size of the highlights. Higher values give smaller, sharper highlights (Blinn-Phong) |
| Gamma (0.1 … 9.9) | Gamma correction of the final color. For *overlay* it is the mix factor between overlay and original color instead (values above 1 amplify the effect) |
| Exposure (−3 … +3 stops) | Brightness factor 2^stops. With *multiply* and *toneMapping* it scales the light before blending, with the other modes the blended color (in linear color space) |
| Blending | How the brightness is combined with the color |

### Blending modes

| Mode | Effect |
|---|---|
| none | No shading, brightness is ignored |
| multiply | Color × brightness × exposure, in linear color space. Natural looking light |
| hardLight | Strong contrast: dark areas darker, light areas lighter |
| softLight | Like hardLight, but softer |
| overlay | hardLight mixed with the original color, mix factor = Gamma |
| toneMapping | Color × brightness × exposure, compressed with a Reinhard curve. Avoids overexposed areas, also at high exposure |

### Filaments

With **Outside = filaments**, thin structures near the boundary are drawn in the filament color of the coloring. The strength depends on the exterior distance of the pixel.

## Settings

The app settings apply to all fractals.

| Setting | Description |
|---|---|
| CPU count | Number of CPU cores used by the parallel methods |
| CPU oversubscription | Number of chunks per core (1 … 4). Higher values balance the load better if parts of the image take much longer |
| Use series approximation | Skips iterations at the start of the perturbation iteration. Switch off only for comparisons |
| Image resolution | Default width and height of the image in pixels (100 … 8192). Used at app start and when a preset is selected |
| Background color | Color of the window background |

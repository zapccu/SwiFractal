# SwiFractal

SwiFractal is a macOS app for calculating and exploring Mandelbrot and Julia sets. It is written in Swift and SwiftUI and calculates on all CPU cores or on the GPU with Metal. Deep zooms are supported down to pixel distances of about 1e-300 with perturbation, and beyond that with arbitrary precision.

## Features

- **Fractal types:** Mandelbrot set and Julia sets (Julia point freely selectable)
- **Calculation on CPU and GPU**
  - Metal with emulated double precision (48 bit mantissa) for moderate zoom levels
  - Perturbation with series approximation on the GPU and on the CPU for deep zooms
  - Double precision and arbitrary precision (MPFR) on the CPU, sequential or parallel
  - Automatic selection of the fastest method that is precise enough for the current zoom level
- **Coloring**
  - Color tables (smooth gradients, sine tables, LCH tables) and calculated colorings (cosine palettes)
  - Coloring by iteration count, exterior distance, steps or stripes
  - Palette mappings: linear, interpolated, hue (rainbow), dynamic hue, histogram, inverse histogram
  - Color changing parameters: compression, cycles, scale, offset
- **Light and shading:** simple 3D shading, Blinn-Phong shading, filaments, blending modes, gamma and exposure
- **Interior of the Mandelbrot set:** period detection (ring buffer or Brent's algorithm with Newton verification), coloring by period, multiplier |λ| or interior distance
- **Navigation:** zoom by selecting an area, undo, reset, oversampling (anti-aliasing) up to 3×3
- **Presets** for Mandelbrot and Julia sets
- **Import and export** of all parameters as JSON (**File ▸ Import Parameters…** / **Export Parameters…**)
- **Image export** as PNG file (**File ▸ Export Image…**, ⇧⌘E), including the spherical display
- **Spherical display** of the image

## Documentation

- [Fractal types and calculation methods](docs/FractalTypesAndMethods.md)
- [Parameters](docs/Parameters.md): dimensions, iteration control, coloring, light and shading, color changing parameters, settings

## Quick start

1. Select a fractal type and a preset at the top of the window.
2. Click **Draw** (scribble icon) to calculate the image.
3. Drag a rectangle in the image to select an area, then click **Apply** in the notification to zoom in - or - press the "Z" button to enable the "zoom-by-click" mode. Move the mouse pointer over the current image and press the mouse button to zoom in.
4. Change colors, light and shading in the control panel. Changes of color parameters redraw the image without recalculation.
5. Keep the calculation method on **automatic**. The method used is shown in the status bar.

## Installation

1. Download `SwiFractal-<version>.dmg` from the [releases](https://github.com/zapccu/SwiFractal/releases).
2. Open the DMG and drag **SwiFractal** to **Applications**.
3. Start SwiFractal. macOS shows the message *"Apple could not verify 'SwiFractal' is free of malware"*, because the app is not notarized by Apple. Click **Done**.
4. Open **System Settings → Privacy & Security**, scroll down to *"SwiFractal" was blocked* and click **Open Anyway**. Confirm with your password.

This is necessary only once. The app runs on Macs with Apple Silicon. MPFR and GMP are included, Homebrew is not required.

## Requirements

- macOS 26 or later
- A Mac with Apple Silicon (the release DMG contains an arm64 build)
- For building: Xcode 26 and Homebrew with `mpfr`, `gmp` and `pkgconf`

## Packages

| Package | Purpose |
|---|---|
| [Metal64](https://github.com/zapccu/Metal64) | Double-float arithmetic (f64, c64) for Metal shaders |
| [MetalCompute](https://github.com/zapccu/MetalCompute) | Wrapper for Metal compute kernels |
| [SwiftMPx](https://github.com/zapccu/SwiftMPx) | Arbitrary precision floating point numbers (MPFR) |
| [ParSetKit](https://github.com/zapccu/ParSetKit) | Parameter sets with versioning (undo) and JSON import/export |
| [swift-numerics](https://github.com/apple/swift-numerics) | Complex numbers |

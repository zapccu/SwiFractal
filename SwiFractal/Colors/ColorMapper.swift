//
//  MandelbrotColorMapper.swift
//  SwiFractal
//
//  Created by Dirk Braner on 05.07.26.
//

import Foundation
import Accelerate


///
/// Colormapper for fractal calculation results
///
struct ColorMapper : Sendable {
    
    /// Static color table for coloring the interior of the Mandelbrot set based on orbit length
    let category10 = ColorTableStatic("Category10",
        colors: [0x1f77b4, 0xff7f0e, 0x2ca02c, 0xd62728, 0x9467bd, 0x8c564b, 0xe377c2, 0x7f7f7f, 0xbcbd22, 0x17becf],
        defColor: .black, filamentColor: RGBAColor(0.8, 0.9, 1.0)
    )
    
    /// Copy of fractal color parameters
    let colorParameters: FractalColorParameters
    
    /// Copy of fractal calculation limits
    let limits: FractalLimits
    
    /// Copy of histogram of current image
    let histogram: Histogram
    
    /// Copy of precalculated fractal lightning parameters
    let lightning: Lightning
    
    /// Coloring type. Resolved once: every access to `coloringType` creates a new existential box
    let coloring: any Coloring
    
    /// Coloring as color table or nil if coloring is not table based. Used by histogram modes
    let colorTable: (any ColorTable)?
    
    /// Square root of ncycle. Defines how many iterations correlate with 1 cycle.
    let sqrtncycle: Double
    
    /// Dynamic hue mapping: compressed smallest iteration count of the image and range to the largest one
    let huedynMin: Double
    let huedynRange: Double
    
    /// Dynamic hue mapping: largest hue (0.8 = violet), so that low and high iteration counts
    /// don't get the same color
    static let huedynMaxHue: Double = 0.8
    
    /// 3D shading is enabled (simple 3D or Blinn-Phong)
    let uses3DShading: Bool
    
    /// Shading by steps or stripes
    let usesShading: Bool
    
    /// Result flags mapped to default color
    let defaultColorFlags: MandelbrotResultFlags = [.defaultColor, .maxIterations, .calculate]
    
    /// Logarithm of the distance in calculated (oversampled) pixels, at which stripes and steps
    /// are faded out by 50%: 3 image pixels, independent of the oversampling
    let logFadeDistance: Double
    
    /// Initialize colormapper
    /// - Parameters:
    ///   - colorParameters: Color parameters
    ///   - limits: Limits of the calculation
    ///   - histogram: Histogram of the results
    ///   - lightning: Lightning parameters
    ///   - oversampling: Oversampling factor of the results. Default = 1
    init(colorParameters: FractalColorParameters, limits: FractalLimits, histogram: Histogram, lightning: Lightning, oversampling: Int = 1) {
        self.colorParameters = colorParameters
        self.limits = limits
        self.histogram = histogram
        self.lightning = lightning
        self.sqrtncycle = sqrt(max(colorParameters.ncycle, 1))
        
        // The exterior distance of the results is measured in oversampled pixels
        self.logFadeDistance = log(3.0 * Double(max(oversampling, 1)))
        
        let compression = colorParameters.compression
        let minIter = Self.compress(histogram.minValue, compression: compression)
        let maxIter = Self.compress(histogram.maxValue, compression: compression)
        self.huedynMin = minIter
        self.huedynRange = max(maxIter - minIter, 0.0)
        
        let coloring = colorParameters.coloring.coloringType
        self.coloring = coloring
        self.colorTable = coloring as? (any ColorTable)
        
        self.uses3DShading = colorParameters.colorizeOutside.isAny(of: [.blinnPhong, .simple3d])
        self.usesShading = colorParameters.colorizeMode.isAny(of: [.steps, .stripes])
    }
    
    /// Compress smooth iteration value to prevent frequent color changes near Mandelbrot set.
    /// Compression level is defined in colorParameters.compression as n-th root of smoothIter.
    /// 1 = no compression (default), 2 = square root
    /// - Parameter smoothIter: Smooth iteration counter in range 1...MaxIter
    /// - Returns: Compressed smooth iteration counter.
    @inline(__always)
    func compress(smoothIter: Double) -> Double {
        Self.compress(smoothIter, compression: colorParameters.compression)
    }
    
    /// Compress smooth iteration value: n-th root with n = compression
    /// - Parameters:
    ///   - smoothIter: Smooth iteration value
    ///   - compression: Compression level, 1 = no compression
    /// - Returns: Compressed value
    @inline(__always)
    static func compress(_ smoothIter: Double, compression: Int) -> Double {
        let compression = Double(max(compression, 1))
        guard compression > 1 else { return smoothIter }    // No compression
        
        if compression == 2 { return sqrt(smoothIter) }
        if compression == 3 { return cbrt(smoothIter) }
        return pow(smoothIter, 1.0 / compression)
    }
    
    /// Color cycling
    ///
    /// Position in the palette: `fract(smoothIter · scale / √ncycle + offset)`.
    /// Each time the position increases by 1, the palette is passed through once.
    /// - Parameters:
    ///   - smoothIter: Smooth iteration value in range 1...MaxIter. Usually result of *compress()*
    ///   - scale: Frequency of color changing
    ///   - offset: Shift of the palette in palette passes, range 0...1 (1 = one full pass).
    ///     Independent of *scale* and *ncycle*.
    ///   *sqrtncycle* (√ncycle) defines after how many (transformed) iteration steps the palette repeats,
    ///   regardless of the absolute iteration depth. 1 = Full color cycle every 1 iteration (default).
    ///   *sqrtncycle* must be > 0.
    /// - Returns: Position in palette in range 0..<1
    ///
    /// **About scale**
    ///
    /// **Effects on iterations**
    ///
    /// Scale =  0.01 - 1:\
    /// It takes 1/scale iterations to get from one color to next color in color table.
    ///
    /// Scale = 1 - 50:\
    /// Within 1 iteration step palette is passed through *scale* times.
    ///
    /// **Effects on coloring**
    ///
    /// Scale = 0.01 - 0.1:\
    /// Colors are changing very slowly. Glowing effect around Mandelbrot set. Wide color areas, no color ring effects.
    /// Useful for deep zooms with rapidly changing iteration values.
    ///
    /// Scale = 2.0 - 20.0:\
    /// Ring structures. Detailed structures close to Mandelbrot set are better visible.
    ///
    /// Scale = 20.0 - 50.0:\
    /// Moire effects. 3D looks.
    @inline(__always)
    func cycle(smoothIter: Double, scale: Double = 1.0, offset: Double = 0.0) -> Double {
        let position = smoothIter * scale / sqrtncycle + offset
        return position - floor(position)
    }
    
    @inline(__always)
    func smoothstep(_ e0: Double, _ e1: Double, _ x: Double) -> Double {
        let u = min(max((x - e0) / (e1 - e0), 0.0), 1.0)
        return u * u * (3.0 - 2.0 * u)
    }

    /// Shading
    /// - Parameters:
    ///   - cycleIter: Smooth iteration value in range 0...1. Usually result of *cycle()*
    ///   - logPixelDistance: Logarithm of distance to Mandelbrot set
    ///   - stripeAvg: Stripe average value
    ///   - brightness: Brightness. Either 1.0 or the result of *shading3D()*
    /// - Returns: Tuple (color, brightness)
    func shading(cycleIter: Double, logPixelDist: Double, stripeAvg: Double, brightness: Float) -> (RGBAColor, Float) {
        let blending: BlendingMode = .hardLight
        
        var bright = brightness
        var color = coloring.defColor
        var virtualIndex = cycleIter

        // Calculate smooth edge detector. Used to suppress shader effects near the boundary of
        // the Mandelbrot set.
        //let distD = -logDistance / 12.0
        //let dist = Float(1.0 / (1 + exp(-10 * (distD - 0.5))))
        // Faded out by 50% at a distance of 3 image pixels (logFadeDistance)
        let dist = Float(1.0 / (1 + exp(10.0 / 12.0 * (logPixelDist - logFadeDistance))))
        
        // Shaders: steps and/or stripes
        var nshader: Float = 0
        var shader: Float = 0
        
        // Stripe shading
        if stripeAvg > 0 {
            nshader += 1
            shader += Float(stripeAvg)
        }
        
        // Step shading
        if colorParameters.colorizeMode == .steps {
            // Color update: constant color on each major step
            var steps2 = 1.0 / Double(colorParameters.steps)
            virtualIndex = cycleIter - fmod(cycleIter, steps2)

            // Major step: step_s frequency
            var x = Float(fmod(cycleIter, steps2) / steps2)
            let lightStep1: Float = 6 * (1 - pow(x, 5) - pow((1 - x), 100)) / 10
            
            // Minor step: 8 for each major step
            steps2 /= 8
            x = Float(fmod(cycleIter, steps2) / steps2)
            let lightStep2: Float = 6 * (1 - pow(x, 5) - pow((1 - x), 30)) / 10
            
            // Overlay merge between major and minor steps
            let lightStep = blending.blend(base: lightStep2, top: lightStep1)
            nshader += 1
            shader += lightStep
        }
        
        // Applying shaders to brightness
        if nshader > 0 {
            bright = blending.blend(base: Float(bright), top: Float(shader/nshader)) * (1.0 - dist) + dist * bright
        }
        
        color = coloring.getColor(t: virtualIndex)
        return (color, Float(bright))
    }
    
    /// 3D shading
    /// - Parameter normal: Last Z / D
    /// - Returns: Brightness value greater than or equal to 0.0
    func shading3D(normal: Cplx) -> Float {
        var brightness: Float = 1.0                         // Default brightness
        var vecNormal: Vector3<Double> = [0.0, 0.0, 1.0]     // Default normal vector
        
        // Calculate normal vector
        let len = normal.length
        if len.isFinite && len > 0.0 {
            let absNormal = normal / len
            vecNormal = [absNormal.real, absNormal.imaginary, 1.0]
            //vecNormal = vecNormal / sqrt(2.0)
        }
        
        // Simple 3D shading
        if colorParameters.colorizeOutside == .simple3d {
            brightness = lightning.simple3D(vecNormal)
        }
        
        // Blinn Phong 3D shading
        else if colorParameters.colorizeOutside == .blinnPhong {
            brightness = lightning.blinnPhong(vecNormal, blending: lightning.blendingMode)
        }
        
        return brightness
    }
    
    /// Map color based on result flags
    /// - Parameter result: Mandelbrot result
    /// - Returns: Color or nil
    func mapFlags(result: MandelbrotResult) -> RGBAColor? {
        if result.flags.intersects(defaultColorFlags) {
            return coloring.defColor
        }
        else if result.flags.isSet(.error) {
            return .red
        }
        else if result.flags.isSet(.inside) {
            switch colorParameters.colorizeInside {
            case .defaultColor, .fastOrbits:
                return coloring.defColor
            case .distance:
                return coloring.getColor(t: result.distance)
            case .orbits, .brentOrbits:
                let index = Int(result.distance) % category10.count
                let color = category10[index]
                let brightness = Float(pow(0.7, result.smoothIter / 100.0))
                return color.blend(with: brightness, mode: .multiply)
            case .brentLambda:
                let index = Int(result.distance) % category10.count
                let color = category10[index]
                let brightness = Float(1.0 - pow(result.nZ, 4.0))
                return color.blend(with: brightness, mode: .multiply)
            }
        }
        
        return nil
    }
    
    /// Map Mandelbrot iteration result to color
    /// - Parameter result: Mandelbrot iteration result
    /// - Returns: Color
    func mapColor(result: MandelbrotResult) -> RGBAColor {
        
        var color: RGBAColor = coloring.defColor    // The resulting color, initialized with default color
        var brightness: Float = 1.0                 // The brightness 0...1
        
        // Color interior of Mandelbrot set
        if let flagColor = mapFlags(result: result) {
            return flagColor
        }
        
        // 3D shading, calculate brightness in range 0...
        if uses3DShading {
            brightness = shading3D(normal: Cplx(result.normalReal, result.normalImag))
        }
        
        // Compress smooth iteration count in range 1...MaxIter
        let compressedIter = compress(smoothIter: result.smoothIter)
        
        // Cycle colors
        let cycleIter = cycle(smoothIter: compressedIter, scale: colorParameters.scale, offset: colorParameters.offset)

        //
        // Calculate color based on colorize mode
        //
        
        // Shading. Coloring based on stripes and/or steps. colorize mode and palette mode do not matter here
        if usesShading {
            (color, brightness) = shading(cycleIter: cycleIter, logPixelDist: result.distance, stripeAvg: result.stripeAvg, brightness: brightness)
        }
        
        // Color depends on iterations
        else if colorParameters.colorizeMode == .iterations {
            //
            // Color depends on palette mode
            //
            
            // Linear mapping based on color table or calculated colors
            if colorParameters.paletteMode == .linear {
                //color = coloring.getColor(iter: Int(result.smoothIter), maxIter: limits.iterations)
                // Prevent color banding
                let t = result.smoothIter / Double(limits.iterations)
                color = coloring.getColor(t: coloring.cyclic ? t : t * 0.5)
            }
            
            // Interpolated mapping
            else if colorParameters.paletteMode == .interpolated {
                color = coloring.getColor(t: cycleIter)
            }
            
            // Hue mapping: rainbow palette (fully saturated hue circle), controlled by the
            // color changing parameters like interpolated mapping. Independent of the coloring.
            else if colorParameters.paletteMode == .hue {
                color = RGBAColor(hsb: HSB(Float(cycleIter), 1.0, 1.0))
            }
            
            // Dynamic hue mapping: the iteration range of the image (after compression) is mapped to
            // the hue range red ... violet, so the colors adapt to the image at every zoom level.
            // Independent of the coloring, cycles, scale and offset.
            else if colorParameters.paletteMode == .huedyn {
                let t = huedynRange > 0 ? ((compressedIter - huedynMin) / huedynRange).clamped(to: 0...1) : 0.0
                color = RGBAColor(hsb: HSB(Float(t * Self.huedynMaxHue), 1.0, 1.0))
            }
            
            // Histogram mapping
            else if colorParameters.paletteMode == .histogram {
                if let colorTable {
                    let h = histogram.normalize(result)
                    color = colorTable[h]
                }
            }
            
            // Inverse histogram mapping
            else if colorParameters.paletteMode == .inverseHistogram {
                if let colorTable {
                    let h = 1.0 - histogram.normalize(result)
                    color = colorTable[h]
                }
            }
            
            // Normalized interpolated mode
            else if colorParameters.paletteMode == .interpolatedDyn {
                let t = huedynRange > 0 ? ((compressedIter - huedynMin) / huedynRange).clamped(to: 0...1) : 0.0
                color = coloring.getColor(t: colorTable?.cyclic == false ? t * 0.5 : t)
            }
        }
        
        // Color based on distance. Darken the color near the boundary. Filaments, 3D shading and
        // blending are applied afterwards like in the other modes.
        else if colorParameters.colorizeMode == .distance {
            color = coloring.getColor(t: cycleIter)
            if result.distance.isFinite {
                let minBrightness: Double = 0.2
                let edge = smoothstep(-1.0, 1.5, result.distance)       // 0 at boundary, 1 far away
                let k = Float(minBrightness + (1.0 - minBrightness) * edge)
                color = color.scaleRGB(by: k)
            }
        }
        
        // Draw filaments
        if colorParameters.colorizeOutside == .filaments {
            color = RGBAColor.lerpExact(from: color, to: coloring.filamentColor, factor: Float(result.filament))
        }

        // Blending, tone mapping, gamma correction
        return color.blend(with: brightness, lightning: lightning)
    }


}

//
//  ColorMapping.swift
//  SwiFractal
//
//  Created by Dirk Braner on 24.11.24.
//

import Foundation
import Numerics


///
/// Colorize Mode
///
/// Specifies the kind of value used to calculate the color
///
enum ColorizeMode: Int, NamedIntEnum {
    case iterations = 0     // iteration count
    case distance   = 1     // distance to Mandelbrot set
    case steps      = 3     // color steps
    case stripes    = 4     // stripes
}

///
/// Colorize outside
///
/// Outside colorization of a fractal
///
enum ColorizeOutside: Int, NamedIntEnum {
    case simple             // No 3D rendering
    case simple3d           // Simple 3D shading
    case blinnPhong         // Blinn-Phong 3D shading
    case filaments          // Draw filaments
}

///
/// Colorize inside
///
/// Inside colorization of a fractal. Raw values must match constants CI_xxx defined in mandelbrot.h
///
enum ColorizeInside: Int, NamedIntEnum {
    case defaultColor = 0   // Inside of Mandelbrot set is set to default color
    case orbits = 1         // Colorize orbits inside Mandelbrot set using full orbit detection
    case brentOrbits = 2    // Brent's period detection
    case brentLambda = 3    // Brent's period detection with lambda calculation for color assignment
    case fastOrbits = 4     // Use fast orbit detection without coloring the interior of Mandelbrot set
    case distance = 5       // Colorize distance inside Mandelbrot set, implies distance calculation

    /// True if the mode is supported by the Metal perturbation kernel (perturbation.metal).
    /// Cycle verification needs the full C, which can't be represented in Metal at perturbation zoom depths.
    nonisolated var isSupportedByMetalPT: Bool {
        self == .defaultColor || self == .fastOrbits
    }
}

///
/// Color Palette Mode
///
/// Specifies how iteration results are mapped to a color table
///
/// Only used when ColorizeMode = .iterations
///
enum PaletteMode: Int, NamedIntEnum {
    case linear           = 0   // linear color mapping
    case interpolated     = 1   // Interpolation
    case hue              = 2   // Rainbow hue circle, uses the color changing parameters
    case huedyn           = 3   // Hue red ... violet over the iteration range of the image
    case histogram        = 5   // Histogram color mapping
    case inverseHistogram = 6   // Inverse histogram coloring
    case interpolatedDyn  = 7   // Normalized interpolated mode
    
    /// Decode case. The removed mode "cycling" (7) was never implemented and is mapped to *interpolated*
    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let name = try? container.decode(String.self), name == "cycling" {
            self = .interpolated
        }
        else if let raw = try? container.decode(Int.self), raw == 7 {
            self = .interpolated
        }
        else {
            self = try Self.decodeDefault(from: decoder)
        }
    }
}

///
/// Color parameters
///
struct FractalColorParameters: FractalParameters {
    
    /// Coloring name
    var coloringName: String = "Grey-1024"
    
    /// Coloring. Default = Greyscale color table with 1024 colors
    var coloring: EnumColoring = .smooth(smoothColorTable: ColorTableSmooth(
        "Grey-1024", colorPoints: [RGBAColor(80.0/255.0, 80.0/255.0, 80.0/255.0), .white], colorCount: 1024, defColor: .black, filamentColor: RGBAColor(0.8, 0.9, 1.0))
    )
    
    /// Colorize mode: iterations, distance, steps, stripes
    var colorizeMode: ColorizeMode = .iterations
    
    /// Colorize outside\
    /// `.simple`: No shading\
    /// `.simple3D`: Simple 3D shading (fast)\
    /// `.blinnPhong`: Blinn-Phong 3D shading
    var colorizeOutside: ColorizeOutside = .simple
    
    /// Colorize inside\
    /// `.defaultColor`: default color\
    /// `.brentLambda`: Brent's period detection with lambda calculation for color assignment\
    /// `.brentOrbits`: Brent's period detection\
    /// `.distance`: Colorize distance inside Mandelbrot set, implies distance calculation\
    /// `.fastOrbits`: Use fast orbit detection without coloring the interior of Mandelbrot set\
    /// `.orbits`: Colorize orbits inside Mandelbrot set using full orbit detection
    var colorizeInside: ColorizeInside = .defaultColor
    
    /// Palette assignment mode: linear, modulo, hue, huedyn, lchdyn
    var paletteMode: PaletteMode = .linear
    
    /// Stripe density, frequency for stripe average coloring\
    /// Range 0-32\
    /// 0 = No stripes (default)
    var stripes: Int = 0
              
    /// Memory parameter for stripe average coloring\
    /// Range 0-1\
    /// 0 = No stripes, default = 0.9
    var stripeSig: Double = 0.9
    
    /// Step density, frequency for step coloring\
    /// Range 0-100\
    /// 0 = No steps (default)
    var steps: Int = 0
            
    /// Color cycling, must be > 0
    var ncycle: Double = 1.0
    
    /// Color changing frequency
    var scale: Double = 1.0
    
    /// Offset to first color
    var offset: Double = 0.0
    
    /// Color palette compression\
    /// nth root of iteration count, must be > 0
    var compression: Int = 1

}


//
//  ColorTableLCH.swift
//  SwiFractal
//
//  Created by Dirk Braner on 24.08.26.
//

import Foundation
import SwiftUI


///
/// LCH coloring parameters
///
struct LCHParameters: FractalParameters {
    // Lightness parameters
    var lumMin: Double = 75.0           // Minimum brightness in range 0.0...100.0
    var lumRange: Double = 75.0         // Amplitude. Defines the contrast range. A smaller amplitude keeps
                                        // the image bright and reduces deep shadows
    var lumExponent: Double = 1.0       // <1: Luminance is increasing rapidly for small v values
                                        // >1: Luminance is increasing rapidly for high v values
                                        // Range 0.5...3.0
    
    // Chroma/saturation parameters
    var satBase: Double = 28.0          // Base saturation. If this parameter is set to 0.0, dark sections
                                        // will get grey / monochrome
    var satRange: Double = 75.0         // Controls the color intensity in range 1.0...120.0
    var satExponent: Double = 1.0       // <1: Saturation is increasing rapidly for small v values
                                        // >1: Saturation is increasing rapidly for high v values
                                        // Range 0.5...3.0

    // Hue parameters
    var hueStart: Double = 360.0        // Color circle scaling. Controls how fast a color circle is passed throught. Range 1.0...720.0
    var hueRange: Double = 1.0
    var hueExponent: Double = 1.5       // Compressing of color distribution. A value > 1.0 streches the color distribution
                                        // for low iteration counts and compresses it for high iteration counts. A value of 1.0
                                        // results in lineat color distribution
    
}

///
/// LCH color table
///
struct ColorTableLCH : ColorTable {

    enum CodingKeys: String, CodingKey {
        case name, numberOfColors, defColor, filamentColor, fixedSize, parameters
    }

    var name: String
    
    /// Keys of older JSON files, only used for decoding
    private enum LegacyCodingKeys: String, CodingKey {
        case count
    }
    
    /// Desired number of colors. Updated by resize()
    var numberOfColors: Int
    
    /// Return number of colors in table or change color table size
    var count: Int {
        get { self.colors.count }
        set { _ = self.resize(colorCount: newValue) }
    }
    
    var fixedSize: Bool = true
    
    /// Return true if color table is cyclic
    var cyclic: Bool {
        colors.count > 0 && colors.first == colors.last
    }
    
    /// LCH coloring parameters
    var parameters: LCHParameters
    
    /// Color array
    var colors: [RGBAColor] = []
    
    /// Default color
    var defColor: RGBAColor = .black
    
    /// Filament color
    var filamentColor: RGBAColor = RGBAColor(0.8, 0.9, 1.0)

    /// Return gradient colors
    var gradient: [Color] {
        return stride(from: 0, to: colors.count, by: 2).map { colors[$0].color }
    }
    
    /// Init a LCH color table
    /// - Parameters:
    ///   - name: Name of color table
    ///   - parameters: LCH coloring parameters
    ///   - colorCount: Number of colors
    ///   - defColor: Default color
    ///   - filamentColor: Filament color
    init (_ name: String, parameters: LCHParameters, colorCount: Int, defColor: RGBAColor, filamentColor: RGBAColor, fixedSize: Bool = true) {
        self.name = name
        self.parameters = parameters
        self.defColor = defColor
        self.filamentColor = filamentColor
        self.fixedSize = fixedSize
        self.numberOfColors = colorCount
        
        _ = self.resize(colorCount: colorCount)
    }
    
    /// Custom decoder
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name = try container.decode(String.self, forKey: .name)

        // Files exported before the introduction of numberOfColors store the size as "count"
        let numberOfColors: Int
        if let value = try container.decodeIfPresent(Int.self, forKey: .numberOfColors) {
            numberOfColors = value
        }
        else {
            let legacyContainer = try decoder.container(keyedBy: LegacyCodingKeys.self)
            numberOfColors = try legacyContainer.decode(Int.self, forKey: .count)
        }
        
        let defColor = try container.decode(RGBAColor.self, forKey: .defColor)
        let filamentColor = try container.decodeIfPresent(RGBAColor.self, forKey: .filamentColor) ?? RGBAColor(0.8, 0.9, 1.0)
        let fixedSize = try container.decode(Bool.self, forKey: .fixedSize)
        let parameters = try container.decode(LCHParameters.self, forKey: .parameters)

        self.init(name, parameters: parameters, colorCount: numberOfColors, defColor: defColor, filamentColor: filamentColor, fixedSize: fixedSize)
    }
    
    /// Clone color table
    /// - Parameter colorCount: Number of colors in table
    /// - Returns: New color table
    func clone(colorCount: Int = 0) -> ColorTableLCH {
        .init(self.name, parameters: self.parameters, colorCount: colorCount == 0 ? self.count : colorCount,
              defColor: self.defColor, filamentColor: filamentColor, fixedSize: self.fixedSize)
    }
    
    /// Resize color table
    /// - Parameter colorCount: Number of colors
    /// - Returns: Number of colors (could differ from specified number)
    mutating func resize(colorCount: Int) -> Int {
        let numColors = max(colorCount, 2)

        colors = Array(repeating: .black, count: numColors)
        for i in 0..<numColors {
            let di = Double(i) / Double(numColors - 1)
            
            let sinPiDi = sin(Double.pi * di)
            let v = sinPiDi * sinPiDi
            
            // Calculate lightness
            let lProgress = pow(v, parameters.lumExponent)
            let lightness = Float(parameters.lumMin + (parameters.lumRange * lProgress))
                    
            // Calculate chroma / saturation
            let cProgress = pow(1.0 - v, parameters.satExponent)
            let chroma = Float(parameters.satBase + (parameters.satRange * cProgress))
                    
            // Calculate hue
            let hProgress = pow(di, parameters.hueExponent)
            let rawHue = parameters.hueStart + (parameters.hueRange * hProgress)
            let hue = Float(rawHue.truncatingRemainder(dividingBy: 360.0))
            
            colors[i] = RGBAColor(lch: (
                lightness: lightness.clamped(to: 0...100.0), chroma: max(chroma, 0.0), hue: hue < 0.0 ? hue + 360.0 : hue)
            )
        }
        
        self.numberOfColors = numColors
        
        return numColors
    }

}


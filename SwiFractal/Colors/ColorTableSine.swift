//
//  ColorTableSine.swift
//  SwiFractal
//
//  Created by Dirk Braner on 17.08.26.
//

import Foundation
import SwiftUI


///
/// Sine color table
///
struct ColorTableSine : ColorTable {

    enum CodingKeys: String, CodingKey {
        case name, numberOfColors, defColor, filamentColor, fixedSize, thetas
    }
    
    /// Keys of older JSON files, only used for decoding
    private enum LegacyCodingKeys: String, CodingKey {
        case count
    }

    var name: String = "Sine_85_0_15"
    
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
    
    /// Color array
    var colors: [RGBAColor] = [ .white ]
    
    /// Default color
    var defColor: RGBAColor = .black
    
    /// Filament color
    var filamentColor: RGBAColor = RGBAColor(0.8, 0.9, 1.0)

    /// Theta values
    var thetas: [Float] = [0.85, 0.0, 0.15]
    
    /// Return gradient colors
    var gradient: [Color] {
        return self.colors.map(\.color)
    }
    
    /// Init a sine color table
    /// - Parameters:
    ///   - name: Name of color table
    ///   - thetas: Array with 3 theta values in range 0-1
    ///   - colorCount: Number of colors
    ///   - defColor: Default color
    ///   - filamentColor: Filament color
    init (_ name: String, thetas: [Float], colorCount: Int, defColor: RGBAColor, filamentColor: RGBAColor, fixedSize: Bool = true) {
        self.name = name
        self.thetas = thetas.count == 3 ? thetas : [0.85, 0.0, 0.15]
        self.defColor = defColor
        self.filamentColor = filamentColor
        self.fixedSize = fixedSize
        self.numberOfColors = colorCount
        _ = self.resize(colorCount: colorCount)
    }
    
    /// Custom decoder
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let name      = try container.decode(String.self, forKey: .name)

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
        let thetas = try container.decode([Float].self, forKey: .thetas)

        self.init(name, thetas: thetas, colorCount: numberOfColors, defColor: defColor, filamentColor: filamentColor, fixedSize: fixedSize)
    }
    
    /// Clone color table
    /// - Parameter colorCount: Number of colors in table
    /// - Returns: New color table
    func clone(colorCount: Int = 0) -> ColorTableSine {
        .init(self.name, thetas: self.thetas, colorCount: colorCount == 0 ? self.count : colorCount,
              defColor: self.defColor, filamentColor: filamentColor, fixedSize: self.fixedSize)
    }
    
    /// Resize color table
    /// - Parameter colorCount: Number of colors
    /// - Returns: Number of colors (could differ from specified number)
    mutating func resize(colorCount: Int) -> Int {
        let numColors = max(colorCount, 2)
        let pi2 = 2 * Float.pi
        
        self.colors = RGBAColor.linspace(.black, .white, numColors)
        
        for i in 0..<numColors {
            colors[i].red   = 0.5 + 0.5 * sin((colors[i].red   + thetas[0]) * pi2)
            colors[i].green = 0.5 + 0.5 * sin((colors[i].green + thetas[1]) * pi2)
            colors[i].blue  = 0.5 + 0.5 * sin((colors[i].blue  + thetas[2]) * pi2)
        }
        
        // The sine table is periodic: the last color must be exactly the first one. Otherwise
        // float roundings of sin(2π·(1 + θ)) make the table non-cyclic, and it is traversed
        // forth and back (twice as fast and mirrored)
        colors[numColors - 1] = colors[0]
        
        self.numberOfColors = numColors
        
        return numColors
    }

}


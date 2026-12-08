//
//  CalculatedCosineColoring.swift
//  SwiFractal
//
//  Created by Dirk Braner on 17.08.26.
//

import Foundation
import SwiftUI


/// Cosine coloring parameters
struct CosineColoringParameters: FractalParameters {
    var offset: SIMD3<Float>
    var amplitude: SIMD3<Float>
    var frequency: SIMD3<Float>
    var phase: SIMD3<Float>
}

///
/// Cosine coloring
///
struct CosineColoring : Coloring, FractalParameters {

    enum CodingKeys: String, CodingKey {
        case name, defColor, filamentColor, parameters
    }

    /// Name of coloring
    var name: String = "Cosine_Rainbow"

    /// Cosine coloring parameters a, b, c, d
    var parameters: CosineColoringParameters = CosineColoringParameters(
        offset: SIMD3f(0.5, 0.5, 0.5),
        amplitude: SIMD3f(0.5, 0.5, 0.5),
        frequency: SIMD3f(1.0, 1.0, 1.0),
        phase: SIMD3f(0.0, 0.33, 0.67)
    )
    
    /// Convenient access to cosine coloring parameters
    var a: SIMD3f { parameters.offset }
    var b: SIMD3f { parameters.amplitude }
    var c: SIMD3f { parameters.frequency }
    var d: SIMD3f { parameters.phase }
    
    /// Cosine coloring is always cyclic
    var cyclic: Bool { true }
    
    /// Default color
    var defColor: RGBAColor = .black
    
    /// Filament color
    var filamentColor: RGBAColor = RGBAColor(0.8, 0.9, 1.0)

    /// Return gradient with 256 colors
    var gradient: [Color] {
        let t = Double.linspace(0.0, 1.0, 256)
        return t.map { getColor(t: $0).color }
    }
    
    /// Init a cosine calculated coloring
    /// - Parameters:
    ///   - name: Name of coloring
    ///   - offset: Average brightness / color (base value)
    ///   - amplitude: Strength of color amplitude around offset
    ///   - frequency: Repeating factor of channel in interval 0...1
    ///   - phase: Phase shift between the channels. Creates the different colors
    ///   - defColor: Default color
    ///   - filamentColor: Filament color
    init(_ name: String, offset: RGB, amplitude: RGB, frequency: RGB, phase: RGB, defColor: RGBAColor, filamentColor: RGBAColor) {
        self.name = name
        self.parameters = CosineColoringParameters(offset: offset, amplitude: amplitude, frequency: frequency, phase: phase)
        self.defColor = defColor
        self.filamentColor = filamentColor
    }
    
    /// Init a cosine calculated coloring
    /// - Parameters:
    ///   - name: Name of coloring
    ///   - parameters: Cosine coloring parameters (tuple of 4 Floats representing a/offset, b/amplitude ,c/frequency, d/phase)
    ///   - defColor: Default color
    ///   - filamentColor: Filament color
    init(_ name: String, parameters: CosineColoringParameters, defColor: RGBAColor, filamentColor: RGBAColor) {
        self.name = name
        self.parameters = parameters
        self.defColor = defColor
        self.filamentColor = filamentColor
    }
    
    /// Custom decoder
    /// - Parameter decoder: Decoder
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
            
        let name = try container.decode(String.self, forKey: .name)
        let defColor = try container.decode(RGBAColor.self, forKey: .defColor)
        let filamentColor = try container.decodeIfPresent(RGBAColor.self, forKey: .filamentColor) ?? RGBAColor(0.8, 0.9, 1.0)
        let parameters = try container.decode(CosineColoringParameters.self, forKey: .parameters)

        self.init(name, parameters: parameters, defColor: defColor, filamentColor: filamentColor)
    }
    
    /// Clone color table
    /// - Parameter colorCount: Number of colors in table. Ignored.
    /// - Returns: New color table
    func clone(colorCount: Int = 0) -> CosineColoring {
        .init(self.name, parameters: self.parameters, defColor: defColor, filamentColor: filamentColor)
    }
    
    /// Get color base on transformed iteration counter
    /// - Parameter t: Transformed smooth iteration counter in range 0...1
    /// - Returns: Color
    func getColor(t: Double) -> RGBAColor {
        // 2 * π * (c * t + d)
        let tau: Float = 2.0 * .pi
        let inner = tau * (c * Float(t) + d)
            
        let cosVector = SIMD3f(
            cos(inner.x),
            cos(inner.y),
            cos(inner.z)
        )

        // a + b * cos(...)
        let rgb = a + b * cosVector
        return RGBAColor(rgb: rgb.clamped)
    }
    
    /// Get color based on integer iteration counter considering cyclic and non cyclic color tables
    /// - Parameters:
    ///   - iter: Iteration counter
    ///   - maxIter: Max iterations
    /// - Returns: Color
    func getColor(iter: Int, maxIter: Int = 0) -> RGBAColor {
        guard iter > 0 && maxIter >= iter else { return defColor }
        let t = Double(iter) / Double(maxIter)
        return getColor(t: t)
    }
    
    func getColor(vindex: Double) -> RGBAColor {
        return getColor(t: vindex.clamped)
    }
    
}


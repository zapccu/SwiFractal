//
//  JuliaParameters.swift
//  SwiFractal
//
//  Created by Dirk Braner on 27.07.26.
//

import Foundation
import SwiftMPx


///
/// Static Julia calculation parameters
///
nonisolated struct JuliaParameters<RT: PreciseFloatingPoint> : FractalData {

    /// Return default dimensions
    static var defaultDimensions: FractalDimensions<RT> {
        FractalDimensions<RT>(cornerX: -1.5, cornerY: -1.5, sizeX: 3.0, sizeY: 3.0)
    }
    
    /// Return default parameters
    static var defaultData: JuliaParameters<RT> {
        return JuliaParameters<RT>(dimensions: defaultDimensions)
    }
    
    var initialMapping: InitialValueMapping<CT> {
        .init(kind: .julia, constant: CT(cPointX, cPointY), precision: dimensions.precision.bits)
    }
    
    /// Name of fractal
    var name: String = "JuliaSet"
    
    /// Fractal dimensions
    var dimensions: FractalDimensions<RT>
    
    // Lightning parameters
    var lightParameters: LightningParameters = LightningParameters()
    
    // Mandelbrot limits
    var limits: FractalLimits = FractalLimits()

    // Coloring parameters
    var colorParameters: FractalColorParameters = FractalColorParameters()
    
    /// Real value of complex point of Julia set
    var cPointX: RT
    
    /// Imaginary value of complex point of Julia set
    var cPointY: RT
    
    /// Get or set cPointX as String
    var strCPointX: String {
        get { cPointX.toString()}
        set { cPointX = RT(newValue, precision: dimensions.precision.bits ) }
    }
    
    /// Get or set cPointY as String
    var strCPointY: String {
        get { cPointY.toString()}
        set { cPointY = RT(newValue, precision: dimensions.precision.bits ) }
    }
    
    /// Return supported calculation methods
    var supportedCalculationMethods: [CalculationMethod] {
        [.sequential, .parallel, .metalcompute ]
    }
    
    /// Initialize Julia set parameters
    /// - Parameters:
    ///   - dimensions: Fractal dimensions
    ///   - cPointX: Real part of Julia point
    ///   - cPointY: Imaginary part of Julia point
    init(dimensions: FractalDimensions<RT> = defaultDimensions, cPointX: RT = .zero, cPointY: RT = .zero) {
        self.dimensions = dimensions
        self.cPointX    = cPointX
        self.cPointY    = cPointY
        self.name       = "JuliaSet"
    }
    
    /// Convert dimensions of current JuliaParameters struct to Double
    /// - Returns: Copy of current JuliaParameters struct
    func toDouble() -> JuliaParameters<Double> {
        let newDimensions = dimensions.toDouble()
        var newJuliaParameters = JuliaParameters<Double>(dimensions: newDimensions)
        
        newJuliaParameters.name            = name
        newJuliaParameters.lightParameters = lightParameters
        newJuliaParameters.limits          = limits
        newJuliaParameters.colorParameters = colorParameters
        newJuliaParameters.cPointX         = cPointX.asDouble
        newJuliaParameters.cPointY         = cPointY.asDouble
        
        return newJuliaParameters
    }
    
    /// Convert dimensions of current JuliaParameters struct to MPFloat
    /// - Parameter precision: Precision of dimension values
    /// - Returns: Copy of current JuliaParameters struct
    func toMPFloat(precision: Int) -> JuliaParameters<MPFloat> {
        let newDimensions = dimensions.toMPFloat(precision: precision)
        var newJuliaParameters = JuliaParameters<MPFloat>(dimensions: newDimensions)
        
        newJuliaParameters.name            = name
        newJuliaParameters.lightParameters = lightParameters
        newJuliaParameters.limits          = limits
        newJuliaParameters.colorParameters = colorParameters
        newJuliaParameters.cPointX         = cPointX.toMPFloat(precision: precision)
        newJuliaParameters.cPointY         = cPointY.toMPFloat(precision: precision)

        return newJuliaParameters
    }
    
}


//
//  InitialValueMapping.swift
//  SwiFractal
//
//  Created by Dirk Braner on 07.10.26.
//

import Foundation


///
/// Maps a pixel coordinate to (z0, c, d0). Contains only the constants needed.
///
nonisolated struct InitialValueMapping<CT: ComplexNumber>: Sendable {
    
    /// The fractal kind
    let kind: FractalKindID
    
    /// Mandelbrot: z0 (= zero), Julia: c
    let constant: CT
    
    /// Start value of the derivative. Mandelbrot: 0, Julia: 1.
    /// Created once, so no value is allocated per pixel.
    let d0: CT
    
    /// Initialize mapping
    /// - Parameters:
    ///   - kind: The fractal kind
    ///   - constant: Mandelbrot: z0 (= zero), Julia: c
    ///   - precision: Calculation precision in bits. Used for d0
    init(kind: FractalKindID, constant: CT, precision: Int) {
        self.kind = kind
        self.constant = constant
        self.d0 = kind == .mandelbrot ? CT(0.0, 0.0, precision: precision) : CT(1.0, 0.0, precision: precision)
    }
    
    /// Return start values z0 and c for iteration depending on fractal kind
    /// - Parameter v: Variable value, usually complex point C
    /// - Returns: Tuple (z0, c, d0)
    @inline(__always)
    func values(for v: CT) -> (z0: CT, c: CT, d0: CT) {
        switch kind {
        case .mandelbrot: return (constant, v, d0)
        case .julia:      return (v, constant, d0)
        }
    }
    
}

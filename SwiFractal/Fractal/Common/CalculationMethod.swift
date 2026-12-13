//
//  DrawMethod.swift
//  SwiFractal
//
//  Created by Dirk Braner on 03.04.26.
//

///
/// Calculation methods
///
enum CalculationMethod : String, CaseIterable, Identifiable {
    case automatic              // Selected by FractalController.resolveMethod() depending on the required precision
    case sequential
    case sequentialPerturbation
    case parallel
    case parallelPerturbation
    case metalcompute
    case metalPerturbation      // Perturbation on the GPU (Mandelbrot only)
    
    var id: String { "\(Self.self).\(self.rawValue)" }
}


extension CalculationMethod {
    
    /// Check if the method is precise enough for the required precision.
    ///
    /// - Metal (Metal64) needs at most 48 bits for absolute coordinates.
    /// - Perturbation needs the pixel distance in Double's exponent range (strategy not .arbitrary).
    /// - The other methods calculate in Double or MPFloat and are always precise enough.
    /// - Parameters:
    ///   - strategy: Render strategy of the current area
    ///   - requiredBits: Required number of bits for absolute coordinates
    /// - Returns: nil if the method is precise enough, otherwise an error message
    func precisionError(strategy: RenderPrecisionStrategy, requiredBits: Int) -> String? {
        switch self {
        case .metalcompute:
            let available = RenderPrecisionStrategy.metal64Bits
            return requiredBits <= available ? nil :
                "Precision of Metal insufficient (\(requiredBits) bits required, \(available) available). Select another calculation method."
        case .metalPerturbation, .parallelPerturbation, .sequentialPerturbation:
            return strategy != .arbitrary ? nil :
                "Perturbation not possible, pixel distance is out of Double's exponent range (\(requiredBits) bits required). Select another calculation method."
        default:
            return nil
        }
    }
    
}

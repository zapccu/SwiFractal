//
//  MetalPTParameters.swift
//  SwiFractal
//
//  Parameters of the Metal perturbation kernel (perturbation.metal)
//

import Foundation
import Metal64
import MetalCompute

///
/// Real value with f64 mantissa and int exponent: value = m * 2^e.
/// Must match exactly with the Metal struct ExpReal (c64e.h).
///
nonisolated struct MetalExpReal {
    var m: Float2           // f64 mantissa, |m| in [0.5, 1) or 0
    var e: Int32            // Exponent
    var reserved: Int32 = 0 // Padding
    
    init(_ value: Double) {
        guard value.isFinite, value != 0 else {
            m = Float2(0.0)
            e = 0
            return
        }
        let exponent = Int(value.exponent) + 1          // value = mantissa * 2^exponent, |mantissa| in [0.5, 1)
        m = Float2(scalbn(value, -exponent))
        e = Int32(exponent)
    }
}

///
/// Complex value with c64 mantissa and a shared int exponent: value = m * 2^e.
/// Must match exactly with the Metal struct ExpComplex (c64e.h).
///
nonisolated struct MetalExpComplex {
    var m: Complex2             // c64 mantissa
    var e: Int32                // Exponent
    var reserved0: Int32 = 0    // Padding, struct size must be 32 bytes like in Metal
    var reserved1: Int32 = 0
    var reserved2: Int32 = 0
    
    init(_ value: Cplx) {
        let re = value.real
        let im = value.imaginary
        guard re.isFinite, im.isFinite, re != 0 || im != 0 else {
            m = Complex2(0.0, 0.0)
            e = 0
            return
        }
        let larger = max(abs(re), abs(im))
        let exponent = Int(larger.exponent) + 1
        m = Complex2(scalbn(re, -exponent), scalbn(im, -exponent))
        e = Int32(exponent)
    }
}

///
/// Parameters of the Metal perturbation kernel.
/// Must match exactly with the Metal struct PTParameters (perturbation.metal).
///
nonisolated struct MetalPTParameters: MetalArgument {
    var width: Int32            // Image width (oversampled)
    var refCount: Int32         // Number of elements of the reference orbit
    var skipIndex: Int32        // Number of iterations replaced by the series approximation
    var reserved: Int32 = 0     // Padding
    var saA: MetalExpComplex    // Scaled SA coefficients A·r, B·r², C·r³
    var saB: MetalExpComplex
    var saC: MetalExpComplex
    var invRadius: MetalExpReal // 1 / r, SA scaling radius r = largest |Δc|
    
    init(width: Int, refCount: Int, sa: SACoefficients) {
        self.width = Int32(width)
        self.refCount = Int32(refCount)
        self.skipIndex = Int32(sa.skipIndex)
        self.saA = MetalExpComplex(sa.a)
        self.saB = MetalExpComplex(sa.b)
        self.saC = MetalExpComplex(sa.c)
        self.invRadius = MetalExpReal(1.0 / sa.radius)
    }
}

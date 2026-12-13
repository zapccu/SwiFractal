//
//  Statistics.swift
//  SwiFractal
//
//  Created by Dirk Braner on 26.03.26.
//

import Foundation


/// Calculate exponential moving average (EMA) of the stripe values.
///
/// The smoothing factor is the weight of the **previous average** (stripe sigma, close to 1):
///
/// `St = (1 + s · (b - 1)) · St-1 + s · (1 - b) · Xt`\
/// St = New average\
/// Xt = Current value\
/// b = Smoothing factor (0-1), weight of the previous average\
/// s = Smooth iteration factor (0-1)
///
/// With s = 1 this is the standard EMA `St = b · St-1 + (1 - b) · Xt`.
/// With s < 1 (bailout iteration) the last value is only partly included, which avoids
/// discontinuities between iteration bands.
/// The Metal kernels (iteration.metal, perturbation.metal) use the same formula inline.
/// - Parameters:
///   - previousAvg: Previous average value
///   - smooth: Smoothing factor in range 0...1, weight of previous average
///   - newValue: New measure / value
///   - smoothIter: Optional smooth iteration factor in range 0...1. Default = 1.0
/// - Returns: New average value
@inline(__always)
func expMovAvg(previousAvg: Double, smooth: Double, newValue: Double, smoothIter: Double = 1.0) -> Double {
    return (1.0 + smoothIter * (smooth - 1.0)) * previousAvg + smoothIter * (1.0 - smooth) * newValue
}

/// BIAS correction
/// - Parameters:
///   - previousAvg: Previous average value
///   - smooth: Smoothing factor in range 0...1
///   - iter: Iteration count when bailout has been reached
///   - smoothIter: Smooth iteration count
/// - Returns: New average value
///
/// Standard formula: `St = St / (1 - b ^ t)`\
/// Enhanced formula: `St = St / (1 - b ^ t * (1 + s * (b - 1)))`\
/// St = Average\
/// b = Smoothing factor (0-1)\
/// t = Timestep (= iteration count)\
/// s = Timestep (= smooth iteration count)
///
/// We are using the enhanced formula because the last step *t* is incomplete.
/// `(1 + s * (b - 1))` is the part of the weight contributed by the last step.
@inline(__always)
func biasCorrect(previousAvg: Double, smooth: Double, iter: Int, smoothIter: Double) -> Double {
    let denom = (1.0 - Double.pow(smooth, iter) * (1.0 + smoothIter * (smooth - 1.0)))
    guard denom > 1e-12 else { return previousAvg }
    return previousAvg / denom
}

//
//  MandelbrotComputeParameters.swift
//  SwiFractal
//
//  Created by Dirk Braner on 21.03.26.
//

import Foundation
import Metal64

///
/// Parameter structure to be passed to Metal kernel function
///
struct MetalComputeParameters {
    var iterations: Int32
    var bStripes: Int32
    var colorizeInside: Int32
    var bailout: Float
    var logBailout: Float2
    // var div_2_logBailout: Float2
    var stripes: Float2
    var stripeSig: Float2
    var logPixel: Float2
    var invDistThreshold: Float2
    var orbitTolerance: Float2
    var orbitTolerance2: Float2
    var fastOrbitTolerance: Float2
    var orbitLength: Int32
    var reserved: Int32 = 0
    
    /// Maximum orbit buffer length. Must match MAX_ORBIT_LENGTH in mandelbrot.h
    static let maxOrbitLength = 100
}

//
//  FractalLimits.swift
//  SwiFractal
//
//  Created by Dirk Braner on 18.09.26.
//

import Foundation


///
/// Fractal calculation limits
///
struct FractalLimits: FractalParameters {
    
    /// Minimum iteration count. Default = 200
    var minIterationCount: Int = 200
    
    /// Maximum number of iterations. Default = 200
    var iterations: Int = 200
    
    /// Bailout radius. Default = 1e10
    var bailout: Double = 1e10
    
    /// Orbit detection: distance for period candidates. Default = 1e-4 (presets: 1e-15).
    /// A candidate is found if |Z - Z_old| < orbitDelta1, i.e. |Z - Z_old|² < t1 = orbitDelta1².
    var orbitDelta1: Double = 1e-4
    
    /// Orbit detection: factor for cycle verification. Default = 1e4.
    /// The factor applies to the **squared** distance: a verified cycle point z* must satisfy
    /// |z* - Z|² < t2 = orbitDelta1 · orbitDeltaF. The verification radius is
    /// sqrt(orbitDelta1 · orbitDeltaF), e.g. sqrt(1e-15 · 1e4) ≈ 3.2e-6 for the presets,
    /// not orbitDelta1 · orbitDeltaF.
    var orbitDeltaF: Double = 1e4
    
    /// Fast orbit detection: tolerance for the **squared** distance |Z - Z1|² < t3. Default = 1e-10
    var orbitDelta3: Double = 1e-10
    
    /// Limit for fast orbit detection = 20
    var orbitLength: Int = 20
    
    /// Newton tolerance for period/orbit detection. Compared with the squared Newton step. Default = 1e-24
    var newtonTolerance: Double = 1e-24
    
}

///
/// Dynamic calculation limits
///
@dynamicMemberLookup
struct FractalDynamicLimits: FractalParameters {
    let parameters: FractalLimits
    
    /// Number of iterations
    let iterations: Int
    
    /// Logarithm of bailout
    let logBailout: Double
    
    /// Period candidates: |Z - Z_old|² < t1 = orbitDelta1²
    let t1: Double
    /// Cycle verification: |z* - Z|² < t2 = orbitDelta1 · orbitDeltaF (factor on the squared distance)
    let t2: Double
    /// Fast orbit detection: |Z - Z1|² < t3 = orbitDelta3
    let t3: Double
    /// Newton convergence: |Newton step|² < tNewton = newtonTolerance
    let tNewton: Double
    /// Maximum number of Newton steps, depends on the precision
    let newtonSteps: Int

    /// Direct access to fractal limits
    subscript<V>(dynamicMember keyPath: WritableKeyPath<FractalLimits, V>) -> V {
        get { parameters[keyPath: keyPath] }
    }
    
    init(limits parameters: FractalLimits, precision: Int) {
        self.parameters = parameters
        
        self.iterations = parameters.iterations
        
        self.logBailout = log(parameters.bailout)
        
        self.t1 = parameters.orbitDelta1 * parameters.orbitDelta1
        self.t2 = parameters.orbitDelta1 * parameters.orbitDeltaF
        self.t3 = parameters.orbitDelta3
        self.tNewton = parameters.newtonTolerance
        self.newtonSteps = 6 + Int(ceil(log2(Double(max(precision, 53)) / 53.0)))
    }
}

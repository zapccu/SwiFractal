//
//  Histogram.swift
//  SwiFractal
//
//  Created by Dirk Braner on 04.07.26.
//

import Foundation


///
/// Histogram of calculation result matrix
///
struct Histogram {
    
    // Cumulative, normalized values per iteration count, index 0...maxHistValue (maxValue - 1).
    // cumulative[i] indicates the proportion of all "escaped" pixels that have an iteration count <= i.
    private var cumulative: [Double] = []

    /// Maximum histogram value of an element in result matrix == maxValue - 1.
    let maxHistValue: Int
    
    /// Number of result matrix elements matching histogram criteria.
    /// If no element is matching the histogram criteria, all pixels must be set to default color.
    var escapedCount: Int
    
    /// Smallest and largest histogram value (smooth iteration count) of the escaped points.
    /// Both are 0 if no point escaped. Used by dynamic hue mapping.
    private(set) var minValue: Double = 0.0
    private(set) var maxValue: Double = 0.0

    /// Create histogram from result matrix.
    /// - Parameters:
    ///   - result: Result matrix
    ///   - maxValue: Maximum calculation value. For Mandelbrot set this is equal to *maxIterations*.
    init(result: ResultMatrix, maxValue: Int) {
        let maxValue = max(maxValue, 1)             // maxValue must be >= 1
        self.maxHistValue = maxValue - 1
        self.escapedCount = 0

        // Count results with same result value (i.e. iteration count).
        // Result value must be < maxValue and result.isValidHistValue must be true.
        var counts: [Int] = Array(repeating: 0, count: maxValue)
        var minHist = Double.infinity
        var maxHist = -Double.infinity

        // Process internal grid of matrix directly
        for element in result {
            // Count only elements containing valid histogram values
            if element.hasValidHistValue {
                let value = element.histValue
                // Value must fit into array bounds
                let stage = min(Int(value), maxHistValue)
                counts[stage] += 1
                escapedCount += 1
                minHist = min(minHist, value)
                maxHist = max(maxHist, value)
            }
        }
        
        if escapedCount > 0 {
            self.minValue = max(minHist, 0.0)
            self.maxValue = max(maxHist, self.minValue)
        }
        
        if escapedCount == 0 {
            // Result matrix does not contain any histogram values
            self.cumulative = Array(repeating: 0.0, count: maxValue)
            return
        }

        // Build cumulative sum
        var cumulativeCounts: [Int] = Array(repeating: 0, count: maxValue)
        var running = 0
        for i in 0..<maxValue {
            running += counts[i]
            cumulativeCounts[i] = running
        }

        // Normalize to [0, 1]
        self.cumulative = cumulativeCounts.map { Double($0) / Double(escapedCount) }
    }

    /// Normalized histogram value in range 0...1 for a given result value (i.e. smoothIter for Mandelbrot results)
    /// with linear interpolation between surrounding iteration steps for smooth coloring.
    /// - Parameter result: Calculation result
    /// - Returns: Normalized color value in range 0...1.
    func normalize(_ result: MandelbrotResult) -> Float {
        let clamped = max(0.0, result.histValue)
        let lower = min(Int(clamped.rounded(.down)), maxHistValue)
        let upper = min(lower + 1, maxHistValue)
        let fraction = clamped - Double(lower)

        // Interpolate between histogram values
        let histValue = Double.lerp(a: cumulative[lower], b: cumulative[upper], t: fraction)
        
        return Float(histValue)
    }
    
}

//
//  FractalCalculation.swift
//  SwiFractal
//
//  Created by Dirk Braner on 31.07.26.
//
//  Implement calculation functions.
//

import Foundation
import SwiftUI
import SwiftMPx
import Metal64
import MetalCompute


/// Combined calculation result
typealias CombinedResult = (result: ResultMatrix?, info: CalculationInfo)

///
/// Wrapper for fractal calculations
///
enum FractalCalculation<PT: FractalData> {
    
    typealias RT = PT.RT
    typealias CT = RT.CT
        
    /// Calculation function
    typealias CalculationFunction = @concurrent @Sendable (DynamicParameters<PT>) async -> CombinedResult
    
    /// Dictionary with calculation functions for calculation methods
    nonisolated static var calculationFunctions: [CalculationMethod: CalculationFunction] {
        [
            .sequential:                calculateSequential,
            .sequentialPerturbation:    calculateSequentialPT,
            .parallel:                  calculateParallel,
            .parallelPerturbation:      calculateParallelPT,
            .metalcompute:              calculateMetal,
            .metalPerturbation:         calculateMetalPT,
        ]
    }
    
    /// Return calculation function for specified calculation method
    /// - Parameters:
    ///   - method: Calculation method (sequential, parallel, metalcompute)
    ///   - P: Fractal parameters
    /// - Returns: Calculation function or nil if method is not supported
    static func getFunction(method: CalculationMethod, P: PT) -> CalculationFunction? {
        guard P.supportedCalculationMethods.contains(method) else { return nil }
        return calculationFunctions[method]
    }
    
    /// Batch size for progress update and check for cancellation
    nonisolated static var progressBatchSize: Int { 4096 }
    
    /// Iterate a range of points of the coordinate grid
    /// - Parameters:
    ///   - P: Dynamic calculation parameters
    ///   - progress: Calculation progress
    ///   - grid: Grid of complex points
    ///   - range: Range of linear point indices to be calculated
    ///   - results: Result buffer for all points. Only elements in range are written.
    /// - Returns: Number of points with calculation errors
    nonisolated static func calculateChunk(P: DynamicParameters<PT>,
                                           progress: CalculationProgress,
                                           grid: CoordinateGrid<RT>,
                                           range: Range<Int>,
                                           results: UnsafeMutableBufferPointer<MandelbrotResult>) -> Int
    {
        // Initial iteration value mapper
        let mapping = P.initial
        
        // Reusable scratch values for MPComplex, shared by all points of the chunk. Not used for Double precision
        var dScratch = CT.makeScratch(precision: P.precision)   // Scratch value for derivation
        var zScratch = CT.makeScratch(precision: P.precision)   // Scratch value for iteration
        
        var errorCount = 0
        
        var start = range.lowerBound
        while start < range.upperBound {
            let end = min(start + progressBatchSize, range.upperBound)
            for i in start..<end {
                // Check if point is already calculated
                guard results[i].flags.isSet(.calculate) else { continue }
                
                // Initial values of iteration
                let (z0, c, d0) = mapping.values(for: grid[i])
                
                // Calculate point
                let result = calculatePointZ2(Z0: z0, C: c, D0: d0, P: P, dScratch: &dScratch, zScratch: &zScratch)
                if result.flags.isSet(.error) {
                    errorCount += 1
                }
                results[i] = result
            }
            
            // Update progress
            progress.add(end - start)
            
            // Stop the calculation if user pressed the cancel button
            if Task.isCancelled { break }
            start = end
        }
        
        return errorCount
    }
    
    /// Iterate a range of points with perturbation
    /// - Parameters:
    ///   - P: Dynamic calculation parameters
    ///   - progress: Calculation progress
    ///   - deltaGrid: Grid of ΔC values relative to the reference point
    ///   - refPoint: Reference point
    ///   - refOrbit: Reference orbit
    ///   - sa: Series approximation coefficients
    ///   - range: Range of linear point indices to be calculated
    ///   - results: Result buffer for all points. Only elements in range are written.
    /// - Returns: Number of points with calculation errors
    nonisolated static func calculateChunkPT(P: DynamicParameters<PT>,
                                             progress: CalculationProgress,
                                             deltaGrid: CoordinateGrid<Double>,
                                             refPoint: CT,
                                             refOrbit: [Cplx],
                                             sa: SACoefficients,
                                             range: Range<Int>,
                                             results: UnsafeMutableBufferPointer<MandelbrotResult>) -> Int
    {
        var errorCount = 0
        
        var start = range.lowerBound
        while start < range.upperBound {
            let end = min(start + progressBatchSize, range.upperBound)
            for i in start..<end {
                guard results[i].flags.isSet(.calculate) else { continue }
                
                let result = calculatePointZ2PT(deltaC: deltaGrid[i], refC: refPoint, refOrbit: refOrbit, sa: sa, P: P)
                if result.flags.isSet(.error) {
                    errorCount += 1
                }
                results[i] = result
            }
            
            // Update progress
            progress.add(end - start)
            
            // Calculation cancelled by user via UI button
            if Task.isCancelled { break }
            start = end
        }
        
        return errorCount
    }
    
    /// Sequential calculation of Mandelbrot set line by line
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateSequential(P: DynamicParameters<PT>) async -> CombinedResult {
        // Map screen coordinates to absolute complex coordinates
        let grid = P.dimensions.screenGrid(osSize: P.osSize)
        
        // Create result matrix
        let results = ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth)
        
        // Total number of points to be calculated
        let totalCount = results.count   // = osImageWidth * osImageHeight
        
        // Reset the calculation progress
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        let errorCount = calculateChunk(P: P, progress: progress, grid: grid, range: 0..<totalCount, results: results.buffer.pointer)
        
        // Stop the calculation if user pressed the cancel button
        if Task.isCancelled { return CombinedResult(nil, CalculationInfo(state: .cancelled)) }
            
        return CombinedResult(
            results,
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }

    /// Data shared by all points of a perturbation calculation
    struct PerturbationSetup: Sendable {
        let refPoint: CT                    // Reference point in calculation precision
        let refOrbit: [Cplx]                // Reference orbit
        let sa: SACoefficients              // Series approximation coefficients
        let deltaGrid: CoordinateGrid<Double>   // Grid of ΔC values relative to refPoint
    }
    
    /// Compute reference orbit, series approximation coefficients and ΔC grid
    /// - Parameter P: Calculation parameters
    /// - Returns: Perturbation setup
    nonisolated static func preparePerturbation(P: DynamicParameters<PT>) -> PerturbationSetup {
        // Reference point = center of the image
        let refPoint: CT = P.dimensions.refPoint
        
        // Map screen coordinates to relative complex coordinates (grid of ΔC values in Double)
        let deltaGrid = P.dimensions.deltaScreenGrid(refPoint: refPoint, osSize: P.osSize)

        // Compute reference orbit
        let refOrbit = generateReferenceOrbit(refPoint: refPoint, limits: P.limits.parameters)
        
        // Compute series approximation coefficients for reference orbit.
        // The series must be valid for the largest |ΔC| = half diagonal of the image.
        var sa: SACoefficients = .initial
        if P.settings.useSeriesApproximation {
            let halfWidth = P.dimensions.sizeX.toDouble() * 0.5
            let halfHeight = P.dimensions.sizeY.toDouble() * 0.5
            // hypot avoids the underflow of the squares at deep zoom levels
            sa = computeSACoefficients(refOrbit: refOrbit, maxDeltaC: hypot(halfWidth, halfHeight))
        }
        
        return PerturbationSetup(refPoint: refPoint, refOrbit: refOrbit, sa: sa, deltaGrid: deltaGrid)
    }
    
    /// Sequential calculation of Mandelbrot set using perturbation algorithm
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateSequentialPT(P: DynamicParameters<PT>) async -> CombinedResult {
        // Create result matrix
        let results = ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth)

        // Total number of points to be calculated
        let totalCount = results.count   // = osImageWidth * osImageHeight

        // Reset the calculation progress. Glitches are avoided by rebasing, so one pass is sufficient.
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        let setup = preparePerturbation(P: P)
        
        let errorCount = calculateChunkPT(P: P, progress: progress, deltaGrid: setup.deltaGrid, refPoint: setup.refPoint,
                                          refOrbit: setup.refOrbit, sa: setup.sa, range: 0..<totalCount,
                                          results: results.buffer.pointer)
        
        // Calculation cancelled by user via UI button
        if Task.isCancelled { return (nil, CalculationInfo(state: .cancelled)) }
                
        return CombinedResult(
            results,
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }
    
    /// Split the points into chunks and calculate the chunks in parallel.
    /// The number of chunks depends on the number of CPU cores and the oversubscription factor.
    /// - Parameters:
    ///   - P: Calculation parameters
    ///   - totalCount: Number of points
    ///   - chunk: Calculates the points of a range of linear indices, returns the number of errors.
    ///     Chunks write to disjoint ranges of the result buffer.
    /// - Returns: Total number of errors
    nonisolated static func calculateChunksInParallel(P: DynamicParameters<PT>, totalCount: Int,
                                                      chunk: @escaping @Sendable (Range<Int>) -> Int) async -> Int {
        // Number of CPU cores to be used by calculation considering oversubscription
        let coreCount = P.settings.cpuCount
        let oversubscriptionFactor = P.settings.oversubscription

        // Calculate number of chunks and chunk size.
        // Chunk size depends on CPU cores and oversubscription factor
        let targetChunkCount = max(1, coreCount * oversubscriptionFactor)
        let chunkSize = max(1, (totalCount + targetChunkCount - 1) / targetChunkCount)

        return await withTaskGroup(of: Int.self) { group in
            var start = 0
            while start < totalCount {
                let range = start..<min(start + chunkSize, totalCount)
                group.addTask(priority: .high) {
                    chunk(range)
                }
                start = range.upperBound
            }
            
            // Sum up errors of all chunks
            var errors = 0
            for await chunkErrors in group {
                errors += chunkErrors
            }
            return errors
        }
    }

    /// Parallel calculation of Mandelbrot set. The image is split into chunks, which are calculated in parallel.
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateParallel(P: DynamicParameters<PT>) async -> CombinedResult {
        // Map screen coordinates to absolute complex coordinates
        let grid = P.dimensions.screenGrid(osSize: P.osSize)
        
        // Create result matrix
        let results = ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth)

        // Total number of points to be calculated
        let totalCount = results.count   // = osImageWidth * osImageHeight

        // Reset calculation progress
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        let errorCount = await calculateChunksInParallel(P: P, totalCount: totalCount) { range in
            calculateChunk(P: P, progress: progress, grid: grid, range: range, results: results.buffer.pointer)
        }
        
        if Task.isCancelled {
            return CombinedResult(nil, CalculationInfo(state: .cancelled))
        }

        return CombinedResult(
            results,
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }
    
    /// Parallel calculation of Mandelbrot set using perturbation algorithm.
    /// The reference orbit and the series approximation are calculated once, then the image
    /// is split into chunks, which are calculated in parallel.
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateParallelPT(P: DynamicParameters<PT>) async -> CombinedResult {
        // Create result matrix
        let results = ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth)

        // Total number of points to be calculated
        let totalCount = results.count   // = osImageWidth * osImageHeight

        // Reset the calculation progress. Glitches are avoided by rebasing, so one pass is sufficient.
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        // Reference orbit and series approximation (sequential, shared by all chunks)
        let setup = preparePerturbation(P: P)
        if Task.isCancelled { return CombinedResult(nil, CalculationInfo(state: .cancelled)) }
        
        let errorCount = await calculateChunksInParallel(P: P, totalCount: totalCount) { range in
            calculateChunkPT(P: P, progress: progress, deltaGrid: setup.deltaGrid, refPoint: setup.refPoint,
                             refOrbit: setup.refOrbit, sa: setup.sa, range: range, results: results.buffer.pointer)
        }
        
        if Task.isCancelled {
            return CombinedResult(nil, CalculationInfo(state: .cancelled))
        }

        return CombinedResult(
            results,
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }
    
    /// Metal / GPU calculation of Mandelbrot set.
    /// Calculation progress update is not supported.
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Matrix of calculation results in dimensions (height, width)
    @concurrent nonisolated static func calculateMetal(P: DynamicParameters<PT>) async -> CombinedResult {
        // Create the input buffer
        let cplx2Grid: LinearBuffer<Complex2> = P.dimensions.asDouble.mapScreenCoordinates(osSize: P.osSize)
        
        // Metal doesn't report progress during the calculation. Reset the progress,
        // so that the progress indicator doesn't show the value of the previous calculation.
        let progress = P.progress
        progress.reset(total: cplx2Grid.size)
        progress.pass(1)
        
        do {
            let metal = try SharedMetal.compute.get()
            let count = cplx2Grid.size
            
            // Output buffer in Metal layout. The kernel writes into this buffer,
            // the results are decoded directly into the result matrix.
            let output: MetalBuffer<MandelbrotResultMtl> = try metal.makeBuffer(count: count)
            
            if P.initial.kind == .mandelbrot {
                // Compute the Mandelbrot set
                let kernel = try metal.kernel("mandelbrot")
                try await kernel.run(cplx2Grid.pointer, P, count: count, into: output)
            }
            else {
                // Compute the Julia set
                let kernel = try metal.kernel("julia")
                let juliaPoint = P.initial.constant.toCplx()
                try await kernel.run(cplx2Grid.pointer, juliaPoint, P, count: count, into: output)
            }
            
            progress.add(count)
            
            return CombinedResult(
                ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth, metalResults: output),
                CalculationInfo(state: .completed, extendedInfo: P.extendedInfo)
            )
        }
        catch {
            debugPrint(error)
            return CombinedResult(nil, CalculationInfo(state: .error, extendedInfo: P.extendedInfo, message: error.localizedDescription))
        }
    }
    
    /// Metal / GPU calculation of Mandelbrot set with perturbation.
    /// The reference orbit and the series approximation are calculated on the CPU,
    /// the points are iterated on the GPU with extended exponent deltas (c64e).
    /// Interior coloring: only default color and fast orbit detection are supported.
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Matrix of calculation results in dimensions (height, width)
    @concurrent nonisolated static func calculateMetalPT(P: DynamicParameters<PT>) async -> CombinedResult {
        let count = P.osImageWidth * P.osImageHeight
        
        // Metal doesn't report progress during the calculation
        let progress = P.progress
        progress.reset(total: count)
        progress.pass(1)
        
        // Reference orbit, series approximation and ΔC grid (CPU)
        let setup = preparePerturbation(P: P)
        if Task.isCancelled { return CombinedResult(nil, CalculationInfo(state: .cancelled)) }
        
        // ΔC axes with extended exponent
        let deltaReal = setup.deltaGrid.realParts.map { MetalExpReal($0) }
        let deltaImag = setup.deltaGrid.imagParts.map { MetalExpReal($0) }
        let ptParameters = MetalPTParameters(width: setup.deltaGrid.width, refCount: setup.refOrbit.count, sa: setup.sa)
        
        do {
            let metal = try SharedMetal.compute.get()
            let output: MetalBuffer<MandelbrotResultMtl> = try metal.makeBuffer(count: count)
            
            let kernel = try metal.kernel("mandelbrotPT")
            try await kernel.run(deltaReal, deltaImag, setup.refOrbit, P, ptParameters, count: count, into: output)
            
            progress.add(count)
            
            return CombinedResult(
                ResultMatrix(rows: P.osImageHeight, cols: P.osImageWidth, metalResults: output),
                CalculationInfo(state: .completed, extendedInfo: metalPTExtendedInfo(P: P))
            )
        }
        catch {
            debugPrint(error)
            return CombinedResult(nil, CalculationInfo(state: .error, extendedInfo: P.extendedInfo, message: error.localizedDescription))
        }
    }
    
    /// Extended result info of a Metal perturbation calculation.
    /// Orbit data is only available for the interior modes supported by the kernel.
    nonisolated static func metalPTExtendedInfo(P: DynamicParameters<PT>) -> ResultContains {
        var info = P.extendedInfo
        if !P.colorizeInside.isSupportedByMetalPT {
            info.clear(.orbits)
        }
        return info
    }

}


///
/// Shared Metal compute instance.
///
/// Creating MetalCompute is expensive (device, command queue, default library), and the
/// pipeline cache belongs to the instance. So the instance is created once on first use.
/// An initialization error is kept and reported by every Metal calculation.
///
nonisolated enum SharedMetal {
    static let compute: Result<MetalCompute, any Error> = Result { try MetalCompute() }
}

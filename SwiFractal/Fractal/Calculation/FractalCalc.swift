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


///
/// Sendable read-only buffer
///
struct SendableRow<T>: @unchecked Sendable {
    let buffer: UnsafeBufferPointer<T>
}

///
/// Sendable read/write buffer
///
struct SendableMutableRow<T>: @unchecked Sendable {
    let buffer: UnsafeMutableBufferPointer<T>
}

/// Combined calculation result
typealias CombinedResult = (result: Matrix<MandelbrotResult>?, info: CalculationInfo)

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
            .metalcompute:              calculateMetal,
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
    
    /// Iterate an array of complex points
    /// - Parameters:
    ///   - P: Dynamic calculation parameters
    ///   - progress: Calculation progress
    ///   - inRow: Array of complex points
    ///   - outRow: Array of calculation results
    nonisolated static func calculateChunk(P: DynamicParameters<PT>,
                                           progress: CalculationProgress,
                                           inRow: UnsafeBufferPointer<CT>,
                                           outRow: UnsafeMutableBufferPointer<MandelbrotResult>)
    {
        // Initial iteration value mapper
        let mapping = P.initial
        
        let count = outRow.count
        let batch = 4096
        
        var start = 0
        while start < count {
            let end = min(start + batch, count)
            for i in start..<end {
                // Check if point is already calculated
                guard outRow[i].flags.isSet(.calculate) else { continue }
                
                // Initial values of iteration
                let (z0, c, d0) = mapping.values(for: inRow[i])
                
                // Calculate point
                outRow[i] = calculatePointZ2(Z0: z0, C: c, D0: d0, P: P)
            }
            progress.add(end - start)
            if Task.isCancelled { return }
            start = end
        }
    }
    
    /// Sequential calculation of Mandelbrot set line by line
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateSequential(P: DynamicParameters<PT>) async -> CombinedResult {
        // Map screen coordinates to absolute complex coordinates
        let inBuffer = P.dimensions.mapScreenCoordinates(osSize: P.osSize)
        
        // Create result buffer
        let outBuffer = LinearBuffer<MandelbrotResult>(width: P.osImageWidth, height: P.osImageHeight, initialValue: .initialValue)
        
        // Total number of points to be calculated
        let totalCount = outBuffer.pointer.count   // = osImageWidth * osImageHeight
        
        // Reset the calculation progress
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        // Create sendable buffers for current line
        let inChunk  = SendableRow(buffer: UnsafeBufferPointer(rebasing: inBuffer.pointer[0..<totalCount]))
        let outChunk = SendableMutableRow(buffer: UnsafeMutableBufferPointer(rebasing: outBuffer.pointer[0..<totalCount]))

        // Initial value mapper
        let mapper = P.initial
        
        var errorCount: Int = 0
        
        // Update progress batch size
        let batch = 4096
        
        for start in stride(from: 0, to: totalCount, by: batch) {
            let end = min(start + batch, totalCount)
            
            // Calculate points one by one
            for i in start..<end {
                guard outChunk.buffer[i].flags.isSet(.calculate) else { continue }
                
                let (z0, c, d0) = mapper.values(for: inChunk.buffer[i])
                let result = calculatePointZ2(Z0: z0, C: c, D0: d0, P: P)
                if result.flags.isSet(.error) {
                    errorCount += 1
                }
                
                outChunk.buffer[i] = result
            }
            
            // Update progress
            progress.add(end - start)
            
            // Stop the calculation if user pressed the cancel button
            if Task.isCancelled { return CombinedResult(nil, CalculationInfo(state: .cancelled)) }
        }
            
        return CombinedResult(
            Matrix<MandelbrotResult>((P.osImageHeight, P.osImageWidth), grid: Array(outBuffer.pointer)),
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }

    /// Sequential calculation of Mandelbrot set using perturbation algorithm
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Combined calculation result
    @concurrent nonisolated static func calculateSequentialPT(P: DynamicParameters<PT>) async -> CombinedResult {
        // Reference point = center of the image
        let refPoint: CT = P.dimensions.refPoint
                
        // Create result buffer
        let outBuffer = LinearBuffer<MandelbrotResult>(width: P.osImageWidth, height: P.osImageHeight, initialValue: .initialValue)

        // Total number of points to be calculated
        let totalCount = outBuffer.pointer.count   // = osImageWidth * osImageHeight

        // Create sendable output buffer
        let outChunk = SendableMutableRow(buffer: UnsafeMutableBufferPointer(rebasing: outBuffer.pointer[0..<totalCount]))

        // Reset the calculation progress. Glitches are avoided by rebasing, so one pass is sufficient.
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        // Map screen coordinates to relative complex coordinates (array of ΔC values)
        let inBuffer = P.dimensions.mapDeltaScreenCoordinates(refPoint: refPoint, osSize: P.osSize)

        // Compute reference orbit
        let refOrbit = generateReferenceOrbit(refPoint: refPoint, limits: P.limits.parameters)
        
        // Compute series approximation coefficients for reference orbit.
        // The series must be valid for the largest |ΔC| = half diagonal of the image.
        var sa: SACoefficients = .initial
        if P.settings.useSeriesApproximation {
            let halfWidth = P.dimensions.sizeX.toDouble() * 0.5
            let halfHeight = P.dimensions.sizeY.toDouble() * 0.5
            sa = computeSACoefficients(refOrbit: refOrbit, maxDeltaC: (halfWidth * halfWidth + halfHeight * halfHeight).squareRoot())
        }

        // Create sendable input buffer
        let inChunk = SendableRow(buffer: UnsafeBufferPointer(rebasing: inBuffer.pointer[0..<totalCount]))
    
        var errorCount: Int = 0
        
        // Update progress batch size
        let batch = 4096
        
        for start in stride(from: 0, to: totalCount, by: batch) {
            let end = min(start + batch, totalCount)
            
            for i in start..<end {
                guard outChunk.buffer[i].flags.isSet(.calculate) else { continue }
                
                let result = calculatePointZ2PT(deltaC: inChunk.buffer[i].toCplx(), refC: refPoint, refOrbit: refOrbit, sa: sa, P: P)
                if result.flags.isSet(.error) {
                    errorCount += 1
                }
                
                outChunk.buffer[i] = result
            }

            // Update progress
            progress.add(end - start)
            
            // Calculation cancelled by customer via UI button
            if Task.isCancelled { return (nil, CalculationInfo(state: .cancelled)) }
        }
                
        return CombinedResult(
            Matrix<MandelbrotResult>((P.osImageHeight, P.osImageWidth), grid: Array(outBuffer.pointer)),
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo, errorCount: errorCount)
        )
    }

    @concurrent nonisolated static func calculateParallel(P: DynamicParameters<PT>) async -> CombinedResult {
        // Create input and output buffers
        let inBuffer: LinearBuffer<CT> = P.dimensions.mapScreenCoordinates(osSize: P.osSize)
        let outBuffer = LinearBuffer<MandelbrotResult>(width: P.osImageWidth, height: P.osImageHeight, initialValue: .initialValue)

        // Total number of points to be calculated
        let totalCount = outBuffer.pointer.count   // = osImageWidth * osImageHeight

        // Number of CPU cores to be used by calculation considering oversubscription
        let coreCount = P.settings.cpuCount
        let oversubscriptionFactor = P.settings.oversubscription

        // Calculate number of chunks and chunk size.
        // Chunk size depends on CPU cores and oversubscription factor
        let targetChunkCount = coreCount * oversubscriptionFactor
        let chunkSize = max(1, (totalCount + targetChunkCount - 1) / targetChunkCount)

        // Reset calculation progress
        let progress = P.progress
        progress.reset(total: totalCount)
        progress.pass(1)

        await withTaskGroup(of: Void.self) { group in
            var start = 0
            while start < totalCount {
                let end = min(start + chunkSize, totalCount)

                let inChunk  = SendableRow(buffer: UnsafeBufferPointer(rebasing: inBuffer.pointer[start..<end]))
                let outChunk = SendableMutableRow(buffer: UnsafeMutableBufferPointer(rebasing: outBuffer.pointer[start..<end]))

                group.addTask(priority: .high) {
                    calculateChunk(P: P, progress: progress, inRow: inChunk.buffer, outRow: outChunk.buffer)
                }

                start = end
            }
        }
        
        if Task.isCancelled {
            return CombinedResult(nil, CalculationInfo(state: .cancelled))
        }

        return CombinedResult(
            Matrix<MandelbrotResult>((P.osImageHeight, P.osImageWidth), grid: Array(outBuffer.pointer)),
            CalculationInfo(state: .completed, extendedInfo: P.extendedInfo)
        )
    }
    
    /// Extended result info of a Metal calculation.
    /// Interior modes not implemented on the GPU deliver no orbit data, so .orbits is removed.
    /// A later redraw with such a mode then asks for a recalculation.
    nonisolated static func metalExtendedInfo(P: DynamicParameters<PT>) -> ResultContains {
        var info = P.extendedInfo
        if !P.colorizeInside.isSupportedByMetal {
            info.clear(.orbits)
        }
        return info
    }

    /// Metal / GPU calculation of Mandelbrot set.
    /// Calculation progress update is not supported.
    /// - Parameters:
    ///   - P: Calculation parameters
    /// - Returns: Matrix of calculation results in dimensions (height, width)
    @concurrent nonisolated static func calculateMetal(P: DynamicParameters<PT>) async -> CombinedResult {
        // Create the input buffer
        let cplx2Grid: LinearBuffer<Complex2> = P.dimensions.asDouble.mapScreenCoordinates(osSize: P.osSize)
        
        do {
            let metal = try MetalCompute()
            var kernel: ComputeKernel           // Compute kernel
            var result: [MandelbrotResult]      // Calculation result
            
            if P.initial.kind == .mandelbrot {
                kernel = try metal.kernel("mandelbrot")

                // Compute the Mandelbrot set
                result = try await kernel.run(cplx2Grid.pointer, P, count: cplx2Grid.size)
            }
            else {
                kernel = try metal.kernel("julia")
                let juliaPoint = P.initial.constant.toCplx()
                
                // Compute the Julia set
                result = try await kernel.run(cplx2Grid.pointer, juliaPoint, P, count: cplx2Grid.size)
            }
            
            return CombinedResult(
                Matrix<MandelbrotResult>((P.osImageHeight, P.osImageWidth), grid: result),
                CalculationInfo(state: .completed, extendedInfo: metalExtendedInfo(P: P))
            )
        }
        catch {
            debugPrint(error)
            return CombinedResult(nil, CalculationInfo(state: .error, extendedInfo: P.extendedInfo, message: error.localizedDescription))
        }
    }
    
}

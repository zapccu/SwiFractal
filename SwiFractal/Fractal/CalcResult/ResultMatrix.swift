//
//  ResultMatrix.swift
//  SwiFractal
//
//  Matrix of calculation results
//

import Foundation
import MetalCompute


///
/// Matrix of calculation results in row-major order.
///
/// The calculation functions write directly into the buffer, so the results are not copied
/// after the calculation. Every access goes through the buffer reference, which keeps
/// the memory alive.
///
nonisolated struct ResultMatrix: RandomAccessCollection, Sendable {

    /// Result buffer
    let buffer: LinearBuffer<MandelbrotResult>

    /// Number of rows (image height)
    var rows: Int { buffer.height }

    /// Number of columns (image width)
    var cols: Int { buffer.width }

    var startIndex: Int { 0 }
    var endIndex: Int { buffer.size }

    /// Create result matrix. All points are marked for calculation.
    /// - Parameters:
    ///   - rows: Number of rows (image height)
    ///   - cols: Number of columns (image width)
    init(rows: Int, cols: Int) {
        buffer = LinearBuffer(width: cols, height: rows, initialValue: .initialValue)
    }

    /// Create result matrix from the output buffer of a Metal calculation.
    /// The Metal results are decoded directly into the result buffer, without
    /// an intermediate array and without an initial fill.
    /// - Parameters:
    ///   - rows: Number of rows (image height)
    ///   - cols: Number of columns (image width)
    ///   - metalResults: Metal output buffer in row-major order. Must contain at least rows * cols elements.
    init(rows: Int, cols: Int, metalResults: MetalBuffer<MandelbrotResultMtl>) {
        let count = rows * cols
        precondition(metalResults.count >= count, "Result matrix size mismatch")
        buffer = LinearBuffer(width: cols, height: rows) { destination in
            guard count > 0, let source = metalResults.pointer.baseAddress, let target = destination.baseAddress else { return }
            MandelbrotResult.decodeMetal(from: source, into: target, count: count)
        }
    }

    /// Return result by linear index
    @inline(__always)
    subscript(_ i: Int) -> MandelbrotResult {
        buffer.pointer[i]
    }

    /// Return result by row and column
    @inline(__always)
    subscript(_ y: Int, _ x: Int) -> MandelbrotResult {
        buffer.pointer[y * buffer.width + x]
    }

}

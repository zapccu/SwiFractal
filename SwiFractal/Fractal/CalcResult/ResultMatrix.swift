//
//  ResultMatrix.swift
//  SwiFractal
//
//  Matrix of calculation results
//

import Foundation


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

    /// Create result matrix from an array of results (one copy).
    /// - Parameters:
    ///   - rows: Number of rows (image height)
    ///   - cols: Number of columns (image width)
    ///   - results: Results in row-major order. Must contain rows * cols elements.
    init(rows: Int, cols: Int, results: [MandelbrotResult]) {
        precondition(rows * cols == results.count, "Result matrix size mismatch")
        buffer = LinearBuffer(width: cols, height: rows, initialValue: .initialValue)
        _ = buffer.pointer.update(fromContentsOf: results)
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

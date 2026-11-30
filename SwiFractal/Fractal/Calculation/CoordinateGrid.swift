//
//  CoordinateGrid.swift
//  SwiFractal
//
//  Separable grid of complex coordinates
//

import Foundation


///
/// Separable grid of complex coordinates.
///
/// Point (x, y) of the grid is (realParts[x], imagParts[y]). Only width + height values are
/// stored instead of one complex value per pixel. The complex value of a point is created on
/// access by its linear index. For MPFloat the real and imaginary parts are shared (copy on write),
/// so no MPFR value is allocated on access.
///
nonisolated struct CoordinateGrid<RT: PreciseFloatingPoint>: Sendable {

    typealias CT = RT.CT

    /// Real parts of the columns
    let realParts: [RT]

    /// Imaginary parts of the rows
    let imagParts: [RT]

    /// Number of columns
    var width: Int { realParts.count }

    /// Number of rows
    var height: Int { imagParts.count }

    /// Number of points
    var count: Int { realParts.count * imagParts.count }

    /// Return the complex value of a point
    /// - Parameter i: Linear index of the point (row-major order)
    @inline(__always)
    subscript(_ i: Int) -> CT {
        let (y, x) = i.quotientAndRemainder(dividingBy: realParts.count)
        return CT(realParts[x], imagParts[y])
    }

}

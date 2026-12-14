//
//  Helpers.swift
//  SwiFractal
//
//  Created by Dirk Braner on 27.08.26.
//

import Foundation


///
/// Extension for BinaryFloatingPoint to convert degree to radian
///
extension BinaryFloatingPoint {

    /// Convert degree to radian
    @inline(__always)
    public var deg2rad: Self {
        Self.pi * self / 180.0
    }

}

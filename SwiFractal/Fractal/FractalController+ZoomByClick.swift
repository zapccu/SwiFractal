//
//  FractalController+ZoomByClick.swift
//  SwiFractal
//
//  Created by Dirk Braner on 26.12.26.
//

import SwiftUI


extension FractalController {
 
    /// Return true if the zoom by click mode can be toggled
    var canToggleZoomByClickMode: Bool {
        isZoomByClickMode || !isCalculating
    }
    
}

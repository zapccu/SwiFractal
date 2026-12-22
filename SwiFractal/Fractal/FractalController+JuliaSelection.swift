//
//  FractalController+JuliaSelection.swift
//  SwiFractal
//
//  Created by Dirk Braner on 18.12.26.
//

import SwiftUI
import SwiftMPx


///
/// Julia set selection mode (issue #96)
///
/// While a Mandelbrot set is shown, the mode is toggled with the "J" button (or key).
/// When the mode is active, a small preview of the Julia set at the mouse position is rendered
/// while the mouse is moved over the Mandelbrot set. The preview replaces the parameter
/// view in the control view (issue #98). A mouse click replaces the Mandelbrot set
/// by the Julia set at the selected point, calculates it and disables the mode.
///
extension FractalController {

    /// Size of the Julia set preview image
    static let juliaPreviewSize = CGSize(width: 250, height: 250)

    /// Maximum number of iterations for the preview. Keeps the preview responsive
    static let juliaPreviewMaxIterations = 1000

    /// Debounce time for preview calculations while the mouse is moving
    static let juliaPreviewDebounce: Duration = .milliseconds(15)

    /// Return true if the Julia set selection mode can be toggled
    var canToggleJuliaSelectionMode: Bool {
        isJuliaSelectionMode || (isMandelbrot && !isCalculating)
    }

    /// Toggle Julia set selection mode
    func toggleJuliaSelectionMode() {
        if isJuliaSelectionMode {
            exitJuliaSelectionMode()
        }
        else {
            enterJuliaSelectionMode()
        }
    }

    /// Enable Julia set selection mode. Only possible if a Mandelbrot set is shown.
    func enterJuliaSelectionMode() {
        guard isMandelbrot && !isJuliaSelectionMode else { return }
        selection.reset()
        isJuliaSelectionMode = true
        info.currentAction = "Julia set selection"

        // Show a preview immediately if the mouse pointer is over the image
        if cursorLocation.physicalLocation != .zero {
            updateJuliaPreview(at: cursorLocation.location)
        }
    }

    /// Disable Julia set selection mode and remove the preview
    func exitJuliaSelectionMode() {
        guard isJuliaSelectionMode else { return }
        juliaPreviewTask?.cancel()
        juliaPreviewTask = nil
        juliaPreviewImage = nil
        juliaPreviewPointX = ""
        juliaPreviewPointY = ""
        isJuliaSelectionMode = false
        info.currentAction = "Idle"
    }

    /// Flip a physical view location on the Y-axis
    /// - Parameter location: Location in view coordinates
    /// - Returns: Location in image coordinates (origin bottom left)
    func flipped(_ location: CGPoint) -> CGPoint {
        CGPoint(x: location.x, y: resolution.height - location.y)
    }

    /// Map a point of the image to a complex point of the current fractal
    /// - Parameter point: Point in image coordinates (flipped, without oversampling)
    /// - Returns: Complex point
    func complexPoint(at point: CGPoint) -> (MPFloat, MPFloat) {
        dimensions.mapPoint(point, resolution: resolution, oversampling: 1)
    }

    /// Create Julia set parameters for a point of the current Mandelbrot set.
    /// Limits, color and lightning parameters are taken from the current fractal.
    /// - Parameter point: Point in image coordinates (flipped, without oversampling)
    /// - Returns: Julia set parameters with arbitrary precision
    func juliaParameters(at point: CGPoint) -> JuliaParameters<MPFloat> {
        let (cPointX, cPointY) = complexPoint(at: point)
        var parameters = JuliaParameters<MPFloat>(cPointX: cPointX, cPointY: cPointY)
        parameters.limits          = fractal.getLimits()
        parameters.colorParameters = fractal.getColorParameters()
        parameters.lightParameters = fractal.getLightningParameters()
        return parameters
    }

    /// Replace the current Mandelbrot set by the Julia set at a point
    /// - Parameter point: Point in image coordinates (flipped, without oversampling)
    /// - Returns: True if the fractal was replaced
    @discardableResult
    func applyJuliaSet(at point: CGPoint) -> Bool {
        let parameters = juliaParameters(at: point)
        switch kind {
        case .mandelbrotDP:
            setFractal(kind: .juliaDP(Julia(juliaParameters: parameters.toDouble())))
        case .mandelbrotAP:
            setFractal(kind: .juliaAP(Julia(juliaParameters: parameters)))
        case .juliaDP, .juliaAP:
            return false
        }
        return true
    }

    /// Mouse click in Julia set selection mode: replace the Mandelbrot set by the Julia set,
    /// disable the selection mode and calculate the Julia set
    /// - Parameter point: Point in image coordinates (flipped, without oversampling)
    func selectJuliaSet(at point: CGPoint) {
        guard isJuliaSelectionMode, !isCalculating else { return }
        guard point.x >= 0, point.y >= 0, point.x < resolution.width, point.y < resolution.height else { return }

        exitJuliaSelectionMode()
        guard applyJuliaSet(at: point) else { return }

        // A method selected for the Mandelbrot set may not be supported by Julia sets
        let method = fractal.getSupportedCalculationMethods().contains(calculationMethod)
            ? calculationMethod : .automatic
        startDrawing(method: method)
    }

    /// Mouse moved in Julia set selection mode: calculate a new preview.
    /// A pending or running preview calculation is cancelled.
    /// - Parameter point: Point in image coordinates (flipped, without oversampling)
    func updateJuliaPreview(at point: CGPoint) {
        guard isJuliaSelectionMode else { return }

        juliaPreviewTask?.cancel()

        // Preview is always calculated in Double precision
        var parameters = juliaParameters(at: point).toDouble()
        parameters.limits.iterations = min(parameters.limits.iterations, Self.juliaPreviewMaxIterations)
        parameters.dimensions.oversampling = 1
        let (cPointX, cPointY) = complexPoint(at: point)
        let pointX = cPointX.toString()
        let pointY = cPointY.toString()

        juliaPreviewTask = Task {
            try? await Task.sleep(for: Self.juliaPreviewDebounce)
            guard !Task.isCancelled else { return }

            guard let image = await Self.renderJuliaPreview(parameters: parameters) else { return }
            guard !Task.isCancelled, isJuliaSelectionMode else { return }

            juliaPreviewImage = image
            juliaPreviewPointX = pointX
            juliaPreviewPointY = pointY
        }
    }

    /// Calculate and render a Julia set preview image
    /// - Parameter parameters: Julia set parameters
    /// - Returns: Preview image or nil on error or cancellation
    static func renderJuliaPreview(parameters: JuliaParameters<Double>) async -> CGImage? {
        let julia = Julia<Double>(juliaParameters: parameters)
        let combinedResult = await julia.calculate(method: .parallel, resolution: juliaPreviewSize,
                                                   progress: CalculationProgress())
        guard !Task.isCancelled,
              combinedResult.info.state.isSet(.completed),
              let result = combinedResult.result else { return nil }

        let limits = julia.getLimits()
        let histogram = Histogram(result: result, maxValue: limits.iterations)
        return await renderImage(result: result, histogram: histogram,
                                 colorParameters: julia.getColorParameters(),
                                 limits: limits,
                                 lightningParameters: julia.getLightningParameters(),
                                 frameSize: juliaPreviewSize, oversampling: 1)
    }

}

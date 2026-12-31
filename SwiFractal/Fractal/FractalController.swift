//
//  FractalController.swift
//  SwiFractal
//
//  Created by Dirk Braner on 21.06.26.
//

import SwiftUI
import SwiftMPx
import ParSetKit


///
/// Enum for fractal kind ID
///
enum FractalKindID: String, CaseIterable {
    case mandelbrot = "Mandelbrot"
    case julia = "Julia"
}

///
/// Enum for fractal kind
/// Supported types:
/// - mandelbrotDP: Mandelbrot set with double precision
/// - mandelbrotAP: Mandelbrot set with arbitrary precision
/// - juliaDP: Julia set with double precision
/// - juliaAP: Julia set with arbitrary precision
///
@MainActor
enum FractalKind {
    case mandelbrotDP(Mandelbrot<Double>)
    case mandelbrotAP(Mandelbrot<MPFloat>)
    case juliaDP(Julia<Double>)
    case juliaAP(Julia<MPFloat>)
}

///
/// Fractal controller class
///
@Observable
@MainActor
class FractalController {

    /// The fractal kind
    var kind: FractalKind

    /// The fractal
    var fractal: any FractalProtocol

    /// Read access to settings
    let settings = AppSettings.shared
    
    /// Image resolution without oversampling
    var resolution: CGSize {
        didSet {
            self.selection = Selection(resolution: resolution, flip: true)
            self.cursorLocation = CursorLocation(resolution: resolution, flip: true)
        }
    }
    
    /// Initial fractal dimensions (always MPFloat)
    var initialDimensions: FractalDimensions<MPFloat>
    
    /// Current fractal dimensions (always MPFloat)
    var dimensions: FractalDimensions<MPFloat>
    
    /// Mouse pointer position
    var cursorLocation: CursorLocation
    
    /// Area or point selection
    var selection: Selection
    
    /// Calculation progress
    let progress = CalculationProgress()
    
    /// Status view information
    var info: Info
    
    /// Calculation result
    @ObservationIgnored var result: ResultMatrix?
    
    /// Histogram
    @ObservationIgnored var histogram: Histogram?
    
    /// Rendered image
    var image: CGImage?
    
    /// Zoomed image
    var zoomedImage: CGImage?
    
    /// Save dialog for the image export is shown
    var isExportingImage: Bool = false
    
    /// Image to be exported. Set by exportImage()
    @ObservationIgnored var exportedImage: PNGImageDocument?
    
    /// Save dialog for the parameter export is shown
    var isExportingParameters: Bool = false
    
    /// Open dialog for the parameter import is shown
    var isImportingParameters: Bool = false
    
    /// Parameters to be exported. Set by exportParameters()
    @ObservationIgnored var exportedParameters: FractalJSONDocument?
    
    /// Display image spherical
    var isSphericalDisplay: Bool = false
    
    /// Flag for signalling zoomed image
    @ObservationIgnored var isImageZoomed: Bool = false

    /// Show calculation progress
    var showsProgress = false
    
    /// Calculation progress
    var progressFraction: Double = 0
    
    /// Calculation pass
    var calculationPass: Int = 0
    
    /// Flag for ongoing calculation
    var isCalculating: Bool = false
    
    /// Calculation state
    /// State of the last calculation (shown in status bar)
    @ObservationIgnored var calcInfo: CalculationInfo = CalculationInfo(state: .idle)
    
    /// Information about the calculation result in `result` (state completed). Unlike calcInfo it
    /// is not changed by failed or cancelled calculations, which don't replace the result.
    @ObservationIgnored var resultInfo: CalculationInfo = CalculationInfo(state: .idle)
    
    /// Stripe parameters used for the stripe average values of the current result,
    /// nil if the result doesn't contain stripe data
    @ObservationIgnored var resultStripes: (stripes: Int, stripeSig: Double)? = nil
    
    /// Calculation method used by the last calculation (automatic resolved)
    @ObservationIgnored var lastMethod: CalculationMethod = .sequential
    
    /// Calculation method selected for the last calculation (may be .automatic).
    /// Used for recalculations, so .automatic is resolved again for the current parameters.
    @ObservationIgnored var lastSelectedMethod: CalculationMethod = .automatic

    /// Clock for time measurement
    @ObservationIgnored let clock: ContinuousClock = ContinuousClock()

    // Timings
    @ObservationIgnored var startTime: ContinuousClock.Instant = .now
    @ObservationIgnored var endTime: ContinuousClock.Instant = .now
    @ObservationIgnored var calculationTime: Duration = .zero
    @ObservationIgnored var drawingTime: Duration = .zero
    
    /// Pending or running redraw, see requestRedraw()
    @ObservationIgnored var redrawTask: Task<Void, Never>?
    
    /// Calculation method selected in the control view
    var calculationMethod: CalculationMethod = .automatic
    
    /// Running calculation started by startDrawing()
    @ObservationIgnored var calculationTask: Task<Void, Never>?
    
    /// Zoom by mouse click mode is active
    var isZoomByClickMode: Bool = false
    
    /// Julia set selection mode is active (see FractalController+JuliaSelection.swift)
    var isJuliaSelectionMode: Bool = false
    
    /// Preview image of the Julia set at the current mouse position
    var juliaPreviewImage: CGImage?
    
    /// Julia point of the preview image (real and imaginary part) as formatted strings
    var juliaPreviewPointX: String = ""
    var juliaPreviewPointY: String = ""
    
    /// Pending or running preview calculation
    @ObservationIgnored var juliaPreviewTask: Task<Void, Never>?
    
    /// Return true if the current fractal is a Mandelbrot set
    var isMandelbrot: Bool {
        switch kind {
        case .mandelbrotDP, .mandelbrotAP: return true
        case .juliaDP, .juliaAP: return false
        }
    }
    
    /// Return true if dimensions changed
    var dimensionsChanged: Bool {
        dimensions != initialDimensions
    }
    
    /// Return true if any parameters changed
    var parametersChanged: Bool {
        fractal.hasChanges || dimensionsChanged
    }
    
    /// Return screen location as formatted String
    var fmtScreenLocation: String {
        String(format: "X: %d, Y: %d", Int(cursorLocation.location.x), Int(cursorLocation.location.y))
    }
    
    /// Return complex location as formatted string
    var fmtComplexLocation: String {
        let (r, i) = dimensions.mapPoint(cursorLocation.location, resolution: resolution, oversampling: 1)
        return "C: \(MPComplex(r, i).toString(digits: 5))"
    }
    
    /// Return calculation time as formatted String
    var fmtCalculationTime: String {
        calculationTime.formatted(
            .time(pattern: .hourMinuteSecond(padHourToLength: 2, fractionalSecondsLength: 3))
        )
    }
    
    /// Return drawing time as formatted string
    var fmtDrawingTime: String {
        drawingTime.formatted(
            .time(pattern: .hourMinuteSecond(padHourToLength: 2, fractionalSecondsLength: 3))
        )
    }
    
    /// Initialize fractal controller
    init() {
        let mandelbrot = Mandelbrot<Double>()
        self.resolution = settings.resolution
        self.initialDimensions = Mandelbrot<Double>.defaultDimensions.asMPFloat
        self.dimensions = Mandelbrot<Double>.defaultDimensions.asMPFloat
        self.kind = .mandelbrotDP(mandelbrot)
        self.fractal = mandelbrot
        self.selection = Selection(resolution: settings.resolution, flip: true)
        self.info = Info()
        self.cursorLocation = CursorLocation(resolution: settings.resolution, flip: true)
    }
    
    /// Clear calculation results
    func clearResults() {
        image = nil
        result = nil
        calcInfo = CalculationInfo(state: .idle)
        resultInfo = CalculationInfo(state: .idle)
        resultStripes = nil
        histogram = nil
    }
    
    /// Set new fractal object and adjust image resolution or fractal dimensions depending
    /// on specified aspect ratio mode.
    /// Reset image, result and histogram.
    /// - Parameters:
    ///   - kind: New fractal
    ///   - fit: Aspect ratio mode. Default = .ignoreAspectRatio
    func setFractal(kind: FractalKind, fit: AspectRatioMode = .ignoreAspectRatio) {
        self.kind = kind
        
        // Julia set selection is only possible for Mandelbrot sets
        if !isMandelbrot {
            exitJuliaSelectionMode()
        }

        switch kind {
        case .mandelbrotDP(let f):
            self.fractal = f
        case .mandelbrotAP(let f):
            self.fractal = f
        case .juliaDP(let f):
            self.fractal = f
        case .juliaAP(let f):
            self.fractal = f
        }
        
        // Clear current calculation results
        clearResults()
        
        // Reset resolution to default settings
        resolution = settings.resolution
        
        // Fit dimensions or image size
        if fit == .fitToImageSize {
            // Fit fractal dimensions to resolution
            fractal.fitDimensionsToImageSize(resolution: settings.resolution)
        }
        else if fit == .fitToFractalSize {
            // Fit resolution to fractal dimensions
            resolution = fractal.fitImageSizeToDimensions(resolution: settings.resolution)
        }
        
        // Store dimensions of new fractal in fractal controller
        dimensions = fractal.getDimensions()
        initialDimensions = dimensions
        
        // Make the coloring selectable. A coloring that is not built-in replaces the previous preset coloring
        FractalAppData.addColoring(coloring: fractal.getColoring(), name: fractal.getColorParameters().coloringName)
    }
    
    /// Undo parameter changes
    func undo() {
        fractal.undo()
        self.dimensions = fractal.getDimensions()
    }
    
    /// Reset parameters
    func reset() {
        fractal.reset()
        // initialDimensions is updated by applyNewParameters(), so take the dimensions from the reset fractal
        self.dimensions = fractal.getDimensions()
        self.initialDimensions = self.dimensions
    }
    
    /// Apply new parameters. Create new fractal object if precision is changing between Double and MPFloat
    func applyNewParameters() {
        // Detect rendering strategy and required precision
        let (strategy, precision) = dimensions.renderStrategy(resolution: resolution)
        
        // Create a new parameter version
        fractal.newVersion()
        
        switch kind {
        case .mandelbrotDP(let f):
            if strategy == .double {
                // Keep Double precision
                f.FP.dimensions = dimensions.toDouble()
                initialDimensions = dimensions
            }
            else {
                // Switch to arbitrary precision
                var p = f.FP.current.toMPFloat(precision: precision.bits)
                p.dimensions = dimensions.toMPFloat(precision: precision.bits)
                setFractal(kind: .mandelbrotAP(Mandelbrot(mandelbrotParameters: p)))
            }
            
        case .mandelbrotAP(let f):
            if strategy == .double {
                // Switch to Double precision
                var p = f.FP.current.toDouble()
                p.dimensions = dimensions.toDouble()
                setFractal(kind: .mandelbrotDP(Mandelbrot(mandelbrotParameters: p)))
            }
            else {
                // Keep arbitrary precision (optionally increase number of precision bits)
                f.FP.dimensions = dimensions.toMPFloat(precision: precision.bits)
                initialDimensions = dimensions
            }

        case .juliaDP(let f):
            if strategy == .double {
                // Keep double precision
                f.FP.dimensions = dimensions.toDouble()
                initialDimensions = dimensions
            }
            else {
                // Switch to arbitrary precision
                var p = f.FP.current.toMPFloat(precision: precision.bits)
                p.dimensions = dimensions.toMPFloat(precision: precision.bits)
                setFractal(kind: .juliaAP(Julia(juliaParameters: p)))
            }

        case .juliaAP(let f):
            if strategy == .double {
                // Switch to double precision
                var p = f.FP.current.toDouble()
                p.dimensions = dimensions.toDouble()
                setFractal(kind: .juliaDP(Julia(juliaParameters: p)))
            }
            else {
                // Keep arbitrary precision (optionally increase number of precision bits)
                f.FP.dimensions = dimensions.toMPFloat(precision: precision.bits)
                initialDimensions = dimensions
            }
        }
        
        selection.reset()
        
        debugPrint("Versions: \(fractal.versionsCount)")
    }
    
    /// Zoom into selected area
    /// - Returns: true if zoomed in
    func zoomArea() {
        guard selection.areaSelected || (selection.pointSelected && isZoomByClickMode) else { return }
        
        var area: CGRect
        
        if selection.areaSelected {
            area = selection.selectedArea
        }
        else if selection.pointSelected {
            let width  = resolution.width / Double(settings.zoomByClickFactor)
            let height = resolution.height / Double(settings.zoomByClickFactor)
            let pt = self.selection.selectedPoint
            area = CGRect(x: pt.x - width/2.0, y: pt.y - height/2.0, width: width, height: height)
        }
        else {
            return
        }

        let dimensionsPrecision = self.dimensions.zoomArea(area: area, resolution: self.resolution)

        switch dimensionsPrecision {
        case .double(let dim):
            self.dimensions = dim.asMPFloat
        case .mpfloat(let dim):
            self.dimensions = dim
        }
    }
    
    /// Handle selection of view area
    /// - Returns: Drag gesture
    func handleSelection() -> some Gesture {
        return DragGesture(minimumDistance: 0)
            .onChanged { event in
                // In Julia set selection mode or zoom by click mode the mouse selects a point, no area
                guard !self.isJuliaSelectionMode && !self.isZoomByClickMode else { return }
                
                self.selection.onChanged(event)
                self.info.selectedArea = self.selection.areaString
            }
            .onEnded{ event in
                self.selection.onEnded(event)
                
                if self.isJuliaSelectionMode {
                    self.selectJuliaSet(at: self.flipped(event.location))
                    return
                }
                else if self.isZoomByClickMode && self.selection.anySelected {
                    self.zoomArea()
                    self.applyNewParameters()
                    //self.isZoomByClickMode = false
                    self.startDrawing()
                }
                else if self.selection.areaSelected {
                    ToastCenter.shared.show("Area selected", systemImage: "checkmark.circle.fill", actionTitle: "Apply zoom") {
                        self.zoomArea()
                        self.applyNewParameters()
                    }
                }
            }
    }
    
    /// Called when mouse is moved in drawing / selection view
    /// - Parameter phase: Hover phase. active or ended
    func mouseMoved(phase: HoverPhase) {
        cursorLocation.onHover(phase: phase)
        
        if isZoomByClickMode {
            let width = resolution.width / Double(settings.zoomByClickFactor)
            let height = resolution.height / Double(settings.zoomByClickFactor)
            let area = CGRect(
                x: cursorLocation.physicalLocation.x - width / 2,
                y: cursorLocation.physicalLocation.y - height / 2,
                width: width,
                height: height
            )
            selection.selectArea(area, state: .movingSelection)
        }
    }

    /// Calculate and draw the current fractal in a background task.
    /// On error or cancellation the current image is kept.
    /// - Parameter method: Calculation method. Default = method selected in the control view
    func startDrawing(method: CalculationMethod? = nil) {
        guard !isCalculating else { return }
        let method = method ?? calculationMethod
        
        info.currentAction = "Drawing ..."

        calculationTask = Task {
            // Render fractal
            beginCalculation()
            let completed = await calculate(method: method)
            if completed && showsProgress {
                // Release the main thread for one frame, so that 100 % is drawn
                // before drawResultSet blocks it again
                try? await Task.sleep(for: .milliseconds(20))
            }
            endCalculation()
            
            // Draw only a new result. On error or cancellation the current image is kept.
            if completed {
                await drawResultSet()
            }
            showsProgress = false

            let methodInfo = method == .automatic ? "Method: automatic (\(lastMethod.rawValue)) " : ""
            info.setState(currentAction: calcInfo.getMessage(),
                statusMessage: completed
                    ? "Calculation time: \(fmtCalculationTime) " +
                      "Rendering time: \(fmtDrawingTime) " + methodInfo
                    : methodInfo
            )
        }

        selection.reset()
    }
    
    /// Cancel a running calculation
    func stopDrawing() {
        calculationTask?.cancel()
        calculationTask = nil
    }

    /// Start of calculation. Initialize timer
    func beginCalculation() {
        startTime = clock.now
        progressFraction = 0
        calculationPass = 0
        showsProgress = false
        isCalculating = true
        isImageZoomed = false
        calcInfo = CalculationInfo(state: .inProgress)
    }
    
    /// End of calculation. Measure calculation time
    func endCalculation() {
        isCalculating = false
        endTime = clock.now
        calculationTime = endTime - startTime
    }
    
    /// Resolve calculation method .automatic depending on the required precision.
    ///
    /// Priority:
    /// 1. Metal (Metal64) if its 48 bit mantissa is sufficient
    /// 2. Metal perturbation if the deltas fit into Double's exponent range (strategies .double and
    ///    .perturbation), the fractal supports it (Mandelbrot) and the interior coloring mode is
    ///    supported by the kernel. Metal perturbation is also used if Double would be sufficient
    ///    for absolute coordinates: it is much faster than the CPU, especially with high iteration counts.
    /// 3. Double precision on CPU (parallel) if Double is sufficient
    /// 4. Perturbation on CPU (parallel) if the deltas fit into Double's exponent range
    /// 5. Arbitrary precision on CPU (parallel) otherwise
    ///
    /// Other methods are returned unchanged.
    /// - Parameter method: Selected calculation method
    /// - Returns: Calculation method to be used
    func resolveMethod(_ method: CalculationMethod) -> CalculationMethod {
        guard method == .automatic else { return method }
        
        let supported = fractal.getSupportedCalculationMethods()
        let (strategy, _) = dimensions.renderStrategy(resolution: resolution)
        let cpuMethod: CalculationMethod = supported.contains(.parallel) ? .parallel : .sequential
        
        // 1. Metal with absolute coordinates
        if supported.contains(.metalcompute)
            && dimensions.isMetal64Sufficient(resolution: resolution) {
            return .metalcompute
        }
        
        switch strategy {
        case .double, .perturbation:
            // 2. Metal perturbation
            if supported.contains(.metalPerturbation)
                && fractal.getColorParameters().colorizeInside.isSupportedByMetalPT {
                return .metalPerturbation
            }
            
            // 3. Double precision on CPU
            if strategy == .double { return cpuMethod }
            
            // 4. Perturbation on CPU
            if supported.contains(.parallelPerturbation) { return .parallelPerturbation }
            if supported.contains(.sequentialPerturbation) { return .sequentialPerturbation }
            return cpuMethod
            
        case .arbitrary:
            // 5. Arbitrary precision on CPU
            return cpuMethod
        }
    }
    
    /// Calculate fractal
    ///
    /// calcInfo is always updated. The current result is replaced only if the calculation completed.
    /// - Parameter method: Calculation method, .automatic is resolved by resolveMethod()
    /// - Returns: True if calculation completed and a new result is available
    @discardableResult
    func calculate(method: CalculationMethod) async -> Bool {
        let poller = Task { [progress] in
            // Short calculations: Don't show the progress if calculation finished within 500 ms
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }

            // Almost finished (progress >= 80%) ? Don't show the progress
            guard progress.fraction < 0.8 else { return }

            self.progressFraction = progress.fraction
            self.calculationPass = progress.passes
            self.showsProgress = true

            while !Task.isCancelled {
                self.progressFraction = progress.fraction
                self.calculationPass = progress.passes
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        defer {
            poller.cancel()
        }
        
        let resolvedMethod = resolveMethod(method)
        lastSelectedMethod = method
        lastMethod = resolvedMethod
        
        // An explicitly selected method may not be precise enough for the current area.
        // Report an error instead of calculating a wrong (pixelated) image.
        let (strategy, precision) = dimensions.renderStrategy(resolution: resolution)
        if let message = resolvedMethod.precisionError(strategy: strategy, requiredBits: precision.bits) {
            self.calcInfo = CalculationInfo(state: .error, message: message)
            return false
        }
        
        // Stripe parameters of this calculation. The stripe average values depend on them
        let colorParameters = fractal.getColorParameters()
        
        let combinedResult = await fractal.calculate(method: resolvedMethod, resolution: resolution, progress: progress)
        
        // Always store the state, so errors and cancellation are reported
        self.calcInfo = combinedResult.info
        
        guard combinedResult.info.state.isSet(.completed), let newResult = combinedResult.result else {
            return false
        }
        
        self.result = newResult
        self.resultInfo = combinedResult.info
        self.resultStripes = combinedResult.info.extendedInfo.isSet(.stripes)
            ? (colorParameters.stripes, colorParameters.stripeSig)
            : nil
        self.histogram = Histogram(result: newResult, maxValue: fractal.getLimits().iterations)
        progressFraction = 1
        return true
    }
    
    /// Return statistical information for calculation result
    /// - Returns: Tuple (number of points inside Mandelbrot set, number of calculation errors)
    func getCalculationStats() -> (inside: Int, errors: Int) {
        guard let result else { return (-1, -1) }
        
        var inside: Int = 0
        var errors: Int = 0

        for r in result {
            if r.flags.isSet(.inside) { inside += 1 }
            if r.flags.isSet(.error) { errors += 1 }
        }
        
        return (inside, errors)
    }
    
    /// Draw results into graphics
    func drawResultSet() async {
        // Check for existing calculation results
        guard self.result != nil, self.histogram != nil else {
            debugPrint("No results to draw")
            return
        }
        
        let colorParameters = fractal.getColorParameters()
        
        // Check if the result contains the data needed by the color parameters
        if let reason = recalculationReason(colorParameters: colorParameters) {
            guard await ToastCenter.shared.showAndWait("\(reason). Image must be recalculated", actionTitle: "Calculate") else {
                return
            }
            
            // Recalculate with the method selected for the last calculation. .automatic is resolved
            // again, because the new interior mode may not be supported by the previous method (Metal).
            // Run in an own task, so that the recalculation isn't cancelled by a following redraw request
            beginCalculation()
            let method = lastSelectedMethod
            let completed = await Task { await self.calculate(method: method) }.value
            endCalculation()
            
            // The progress indicator is shown by calculate(), but only the Draw button hides it
            showsProgress = false
            
            let methodInfo = lastSelectedMethod == .automatic ? " Method: automatic (\(lastMethod.rawValue))" : ""
            info.setState(currentAction: calcInfo.getMessage(), statusMessage: "Calculation time: \(fmtCalculationTime)" + methodInfo)
            guard completed else { return }
        }
        
        // Bind results after a possible recalculation
        guard let result = self.result, let histogram = self.histogram else { return }
        
        // Measure drawing time
        let time1: ContinuousClock.Instant = clock.now
        
        guard let newImage = await Self.renderImage(result: result, histogram: histogram,
                                                    colorParameters: colorParameters,
                                                    limits: fractal.getLimits(),
                                                    lightningParameters: fractal.getLightningParameters(),
                                                    frameSize: resolution,
                                                    oversampling: dimensions.oversampling) else {
            // Cancelled by a newer redraw request
            return
        }
        
        image = newImage
        drawingTime = clock.now - time1
    }
    
    /// Map calculation results to colors and create an image
    /// - Parameters:
    ///   - result: Calculation results
    ///   - histogram: Histogram of the results
    ///   - colorParameters: Color parameters
    ///   - limits: Fractal limits
    ///   - lightningParameters: Lightning parameters
    ///   - frameSize: Image size without oversampling
    ///   - oversampling: Oversampling factor of the results
    /// - Returns: Image or nil if cancelled
    static func renderImage(result: ResultMatrix, histogram: Histogram, colorParameters: FractalColorParameters,
                            limits: FractalLimits, lightningParameters: LightningParameters,
                            frameSize: CGSize, oversampling: Int) async -> CGImage? {
        let size = ISize(width: Int(frameSize.width) * oversampling, height: Int(frameSize.height) * oversampling)
        
        // Create a color mapper
        let mapper = ColorMapper(colorParameters: colorParameters, limits: limits, histogram: histogram,
                                 lightning: Lightning(lightningParameters), oversampling: oversampling)
        
        // Map results to colors in parallel, outside the main actor
        guard let pixels = await mapColors(result: result, mapper: mapper) else {
            return nil
        }
        
        // Create a graphics device and copy the pixels. The image is initialized with black color.
        let graphics = ImageGraphics(frameSize: frameSize, size: size, flip: true)

        return graphics.beginDraw {
            graphics.copyPixels(from: pixels.pointer, width: pixels.width, height: pixels.height)
            return graphics.cgImage
        }
    }
    
    /// Check if the current result contains the data needed for drawing with the color parameters.
    /// Stripe average values and orbit data are calculated during the iteration.
    /// - Parameter colorParameters: Current color parameters
    /// - Returns: Reason for a recalculation or nil if the result can be drawn
    func recalculationReason(colorParameters: FractalColorParameters) -> String? {
        if colorParameters.colorizeMode == .stripes && colorParameters.stripes > 0 {
            guard let resultStripes else {
                return "Results do not contain stripe data"
            }
            if resultStripes.stripes != colorParameters.stripes || resultStripes.stripeSig != colorParameters.stripeSig {
                return "Stripe density has changed"
            }
        }
        if colorParameters.colorizeInside.isNone(of: [.defaultColor, .fastOrbits]) && resultInfo.extendedInfo.notSet(.orbits) {
            return "Results do not contain orbit data"
        }
        return nil
    }
    
    /// Apply a coloring to the current fractal and redraw the image with the existing results
    /// - Parameters:
    ///   - coloring: Coloring
    ///   - name: Name of coloring
    func applyColoring(_ coloring: EnumColoring, name: String) {
        guard coloring != fractal.getColoring() || name != fractal.getColorParameters().coloringName else { return }
        fractal.setColoring(coloring, name: name)
        requestRedraw()
    }
    
    /// Debounce time for redraw requests
    static let redrawDebounce: Duration = .milliseconds(30)
    
    /// Request a redraw of the current results, e.g. after a change of a color parameter.
    /// A pending or running redraw is cancelled, the new redraw starts after a short debounce time.
    /// So dragging a slider doesn't queue a redraw for every intermediate value.
    func requestRedraw() {
        redrawTask?.cancel()
        redrawTask = Task {
            try? await Task.sleep(for: Self.redrawDebounce)
            guard !Task.isCancelled else { return }
            await drawResultSet()
        }
    }
    
    /// Map results to ARGB8888 colors. Rows are colorized in parallel chunks.
    /// - Parameters:
    ///   - result: Calculation results
    ///   - mapper: Color mapper
    /// - Returns: Pixel buffer with result dimensions or nil if cancelled
    @concurrent nonisolated static func mapColors(result: ResultMatrix, mapper: ColorMapper) async -> LinearBuffer<UInt32>? {
        let width = result.cols
        let height = result.rows
        let pixels = LinearBuffer<UInt32>(width: width, height: height, initialValue: 0)
        guard width > 0 && height > 0 else { return pixels }
        
        // Several chunks per core for load balancing
        let chunkCount = ProcessInfo.processInfo.activeProcessorCount * 4
        let rowsPerChunk = max(1, (height + chunkCount - 1) / chunkCount)
        
        await withTaskGroup(of: Void.self) { group in
            var start = 0
            while start < height {
                let rows = start..<min(start + rowsPerChunk, height)
                group.addTask(priority: .userInitiated) {
                    for y in rows {
                        if Task.isCancelled { return }
                        mapRow(y, result: result, mapper: mapper, pixels: pixels.pointer)
                    }
                }
                start = rows.upperBound
            }
        }
        
        return Task.isCancelled ? nil : pixels
    }
    
    /// Map one row of results to colors. Successive equal results are mapped only once.
    /// - Parameters:
    ///   - y: Row
    ///   - result: Calculation results
    ///   - mapper: Color mapper
    ///   - pixels: Pixel buffer with result dimensions. Rows are written by exactly one task.
    nonisolated static func mapRow(_ y: Int, result: ResultMatrix, mapper: ColorMapper,
                                   pixels: UnsafeMutableBufferPointer<UInt32>) {
        let width = result.cols
        let rowStart = y * width
        
        var currentResult = result[rowStart]
        var currentColor = mapper.mapColor(result: currentResult).argb8888
        pixels[rowStart] = currentColor
        
        for x in 1..<width {
            let r = result[rowStart + x]
            if r != currentResult {
                currentResult = r
                currentColor = mapper.mapColor(result: r).argb8888
            }
            pixels[rowStart + x] = currentColor
        }
    }
    
    /// Open the save dialog for exporting the current image as PNG file.
    /// The image is captured here, so a redraw while the dialog is open doesn't change the exported image.
    /// If the image is displayed spherical, the sphere projection is rendered before the dialog opens.
    func exportImage() {
        guard let image else { return }
        let document = PNGImageDocument(image: image)
        
        guard isSphericalDisplay else {
            exportedImage = document
            isExportingImage = true
            return
        }
        
        // Same parameters as in DrawingView
        let background = settings.backgroundColor.resolve(in: EnvironmentValues())
        let angle = Float(fractal.angle).deg2rad
        let elevation = Float(fractal.elevation).deg2rad
        
        Task {
            do {
                exportedImage = try await SphereProjection.project(document, background: background,
                                                                   angle: angle, elevation: elevation)
                isExportingImage = true
            }
            catch {
                ToastCenter.shared.show("Export failed: \(error.localizedDescription)",
                                        systemImage: "exclamationmark.triangle", duration: .seconds(5))
            }
        }
    }
    
    /// Open the save dialog for exporting the current fractal parameters as JSON file
    func exportParameters() {
        do {
            exportedParameters = FractalJSONDocument(jsonString: try kind.exportJSONString())
            isExportingParameters = true
        }
        catch {
            ToastCenter.shared.show("Export failed: \(error.localizedDescription)",
                                    systemImage: "exclamationmark.triangle", duration: .seconds(5))
        }
    }
    
    /// Magnify area of current image
    func zoomImage(area: CGRect) {
        zoomedImage = image?.zoomImage(area: area, frameSize: resolution)
        isImageZoomed = true
    }
    
}

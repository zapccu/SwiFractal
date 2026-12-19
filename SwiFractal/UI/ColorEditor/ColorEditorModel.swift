//
//  ColorEditorModel.swift
//  SwiFractal
//
//  Created by Dirk Braner on 19.12.26.
//

import Foundation
import Observation


///
/// State of the color editor
///
/// The editor works on a copy of a coloring (*draft*). Changes are stored in the colorings file only
/// by *save()*. The model is shared, so an unsaved draft survives closing and reopening the editor window.
///
/// While *showOnFractal* is set, the draft is shown on the current fractal as live coloring.
///
@Observable
@MainActor
final class ColorEditorModel {

    static let shared = ColorEditorModel()

    /// Allowed number of colors of color tables
    static let colorCountRange: ClosedRange<Int> = 2...16384

    /// Library of all colorings
    let library: ColoringLibrary

    /// Working copy of the edited coloring. Nil if nothing is selected.
    var draft: EnumColoring? = nil {
        didSet { if draft != oldValue { pushLiveColoring() } }
    }

    /// Name of the stored coloring the draft is based on. Nil for a new, not yet saved coloring.
    private(set) var savedName: String? = nil
    
    /// Stored coloring shown before a new coloring was started. Shown again, if the new coloring is discarded.
    private var returnName: String? = nil

    /// Show the draft on the current fractal
    var showOnFractal: Bool = true {
        didSet {
            guard showOnFractal != oldValue else { return }
            if showOnFractal {
                pushLiveColoring()
            }
            else {
                // Show the stored version again, then stop the live coloring
                if let storedVersion { library.setLiveColoring(storedVersion) }
                library.setLiveColoring(nil)
            }
        }
    }

    /// Color point tables: first and last color point are identical (the last one is not shown in the editor)
    private(set) var smoothCyclic: Bool = false

    /// Cosine colorings: frequencies are whole numbers, so the palette has no seam between two cycles
    private(set) var cosineWholeFrequencies: Bool = false

    /// Message of the last error or nil
    var errorMessage: String? = nil
    
    /// Status message shown in the editor or nil
    var statusMessage: String? = nil

    init(library: ColoringLibrary = .shared) {
        self.library = library
    }

    //
    // State
    //

    /// Source of the stored coloring the draft is based on. Nil for a new coloring.
    var source: ColoringSource? { savedName.flatMap { library.source(of: $0) } }

    /// True if the draft is a new coloring, which has not been saved yet
    var isNew: Bool { draft != nil && savedName == nil }

    /// True if the draft can be changed. Predefined and preset colorings are read only.
    var isEditable: Bool { isNew || source == .user }

    /// Stored version of the draft
    var storedVersion: EnumColoring? { savedName.flatMap { library.storedColoring(named: $0) } }

    /// True if the draft differs from the stored version
    var hasChanges: Bool {
        guard let draft else { return false }
        return isNew || draft != storedVersion
    }

    /// Trimmed name of the draft
    var draftName: String { draft?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }

    /// Problem with the name of the draft or nil if the name is valid
    var nameProblem: String? {
        guard isEditable else { return nil }
        if draftName.isEmpty { return "Enter a name." }
        if !library.isNameAvailable(draftName, excluding: source == .user ? savedName : nil) {
            return "This name is already in use."
        }
        return nil
    }

    /// True if the draft can be saved
    var canSave: Bool { isEditable && hasChanges && nameProblem == nil }

    //
    // Selection
    //

    /// Select the coloring of the current fractal, if nothing is selected yet
    func selectInitialColoring() {
        guard draft == nil else {
            pushLiveColoring()
            return
        }
        if let name = library.activeColoringName, library.storedColoring(named: name) != nil {
            load(name)
        }
        else if let name = library.allNames.first {
            load(name)
        }
    }

    /// Load a stored coloring into the editor. Unsaved changes are discarded.
    /// - Parameter name: Name of coloring or nil to clear the editor
    func load(_ name: String?) {
        guard let name, let coloring = library.storedColoring(named: name) else {
            savedName = nil
            draft = nil
            library.setLiveColoring(nil)
            return
        }
        savedName = name
        setDraft(coloring)
    }

    /// Set draft and the editor state derived from it
    private func setDraft(_ coloring: EnumColoring) {
        switch coloring {
        case .smooth(let c):
            smoothCyclic = c.colorPoints.count > 1 && c.colorPoints.first == c.colorPoints.last
        case .cosine(let c):
            let f = c.parameters.frequency
            cosineWholeFrequencies = f == f.rounded(.toNearestOrAwayFromZero)
        default:
            break
        }
        draft = coloring
    }

    //
    // Actions
    //

    /// Create a new coloring
    /// - Parameter kind: Kind of coloring
    func newColoring(_ kind: EnumColoring.Kind) {
        if let savedName { returnName = savedName }
        savedName = nil
        setDraft(.template(kind, name: library.uniqueName("New \(kind.rawValue)")))
    }

    /// Clone the draft. The clone is a new coloring, which has not been saved yet.
    func cloneDraft() {
        guard let draft else { return }
        if let savedName { returnName = savedName }
        savedName = nil
        setDraft(draft.renamed(library.uniqueName("\(draftName) copy")))
    }

    /// Save the draft as user coloring
    func save() {
        guard let draft, canSave else { return }
        let coloring = draft.renamed(draftName)
        do {
            try library.save(coloring, replacing: source == .user ? savedName : nil)
            savedName = coloring.name
            self.draft = coloring
            statusMessage = "Saved \"\(coloring.name)\""
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Discard changes. A new coloring is discarded completely, the editor shows the coloring of the fractal.
    func revert() {
        if let storedVersion {
            setDraft(storedVersion)
        }
        else {
            let name = returnName.flatMap { library.storedColoring(named: $0) != nil ? $0 : nil }
            load(name ?? library.allNames.first)
        }
    }

    /// Delete the user coloring, the draft is based on
    func delete() {
        guard let savedName, source == .user else { return }
        do {
            try library.delete(named: savedName)
            load(library.userColoringNames.first ?? library.allNames.first)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Import colorings from file
    /// - Parameter url: URL of file selected by the user
    func importColorings(from url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        do {
            let count = try library.importColorings(from: url)
            statusMessage = "\(count) coloring(s) imported"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Called when the editor window has been closed. Asks with a toast in the main window, whether
    /// unsaved changes are saved or discarded. Without a choice the draft is kept and shown again,
    /// when the editor is opened the next time.
    func editorClosed() {
        guard isEditable && hasChanges else { return }
        let name = draftName.isEmpty ? "Unnamed coloring" : draftName
        Task {
            let choice = await ToastCenter.shared.showAndChoose(
                "Unsaved changes to \"\(name)\"", systemImage: "paintpalette",
                primaryTitle: "Save", secondaryTitle: "Discard")
            switch choice {
            case .primary:
                let problem = nameProblem
                if canSave { save() }
                if !hasChanges {
                    ToastCenter.shared.show("Saved \"\(draftName)\"", systemImage: "checkmark.circle.fill")
                }
                else {
                    let reason = problem ?? errorMessage ?? "unknown error"
                    errorMessage = nil
                    ToastCenter.shared.show("Not saved: \(reason) Open the color editor to fix it.",
                                            systemImage: "exclamationmark.triangle", duration: .seconds(5))
                }
            case .secondary:
                revert()
            case .dismissed:
                break
            }
        }
    }
    
    /// Show the draft on the current fractal
    private func pushLiveColoring() {
        guard showOnFractal, let draft else { return }
        library.setLiveColoring(draft)
    }

    //
    // Editing
    //

    /// Change name of draft
    func setName(_ name: String) {
        draft = draft?.renamed(name)
    }

    /// Change number of colors of a color table
    func setColorCount(_ count: Int) {
        var lower = Self.colorCountRange.lowerBound
        if case .smooth(let c)? = draft { lower = max(lower, c.colorPoints.count) }
        draft?.colorCount = min(max(count, lower), Self.colorCountRange.upperBound)
    }

    // Color point tables

    /// Color points shown in the editor. For a cyclic table the last point (copy of the first one) is hidden.
    var visibleColorPoints: [RGBAColor] {
        guard case .smooth(let c)? = draft else { return [] }
        return smoothCyclic && c.colorPoints.count > 1 ? Array(c.colorPoints.dropLast()) : c.colorPoints
    }

    /// Set the color points shown in the editor. For a cyclic table the first point is appended as last point.
    /// - Parameter points: Color points. Must not be empty.
    func setColorPoints(_ points: [RGBAColor]) {
        guard case .smooth(var c)? = draft, !points.isEmpty else { return }
        var points = points
        if smoothCyclic { points.append(points[0]) }
        c.colorPoints = points
        _ = c.resize(colorCount: max(c.numberOfColors, points.count))
        draft = .smooth(smoothColorTable: c)
    }

    /// Make a color point table cyclic or non cyclic
    func setSmoothCyclic(_ cyclic: Bool) {
        let points = visibleColorPoints
        smoothCyclic = cyclic
        setColorPoints(points)
    }

    /// Insert a color point after the given one. The new color is the mean of the point and its successor.
    func insertColorPoint(after index: Int) {
        var points = visibleColorPoints
        guard points.indices.contains(index) else { return }
        let next = index + 1 < points.count ? points[index + 1] : (smoothCyclic ? points[0] : points[index])
        points.insert(RGBAColor.lerpExact(from: points[index], to: next, factor: 0.5), at: index + 1)
        setColorPoints(points)
    }

    /// Delete a color point. At least one point is kept.
    func deleteColorPoint(at index: Int) {
        var points = visibleColorPoints
        guard points.count > 1, points.indices.contains(index) else { return }
        points.remove(at: index)
        if points.count < 2 { smoothCyclic = false }
        setColorPoints(points)
    }

    /// Move a color point by one position
    /// - Parameters:
    ///   - index: Index of point
    ///   - offset: -1 = up, 1 = down
    func moveColorPoint(at index: Int, by offset: Int) {
        var points = visibleColorPoints
        let target = index + offset
        guard points.indices.contains(index), points.indices.contains(target) else { return }
        points.swapAt(index, target)
        setColorPoints(points)
    }

    /// Change a color point
    func setColorPoint(_ color: RGBAColor, at index: Int) {
        var points = visibleColorPoints
        guard points.indices.contains(index) else { return }
        points[index] = color
        setColorPoints(points)
    }

    // Sine tables

    /// Change a theta value of a sine table
    /// - Parameters:
    ///   - value: Theta in range 0...1
    ///   - channel: 0 = red, 1 = green, 2 = blue
    func setSineTheta(_ value: Float, channel: Int) {
        guard case .sine(var c)? = draft, c.thetas.indices.contains(channel) else { return }
        c.thetas[channel] = value
        _ = c.resize(colorCount: c.numberOfColors)
        draft = .sine(sineColorTable: c)
    }

    // Cosine colorings

    /// Change a cosine parameter
    /// - Parameters:
    ///   - keyPath: Parameter (offset, amplitude, frequency, phase)
    ///   - channel: 0 = red, 1 = green, 2 = blue
    ///   - value: New value
    func setCosineParameter(_ keyPath: WritableKeyPath<CosineColoringParameters, SIMD3<Float>>, channel: Int, value: Float) {
        guard case .cosine(var c)? = draft else { return }
        var value = value
        if keyPath == \CosineColoringParameters.frequency && cosineWholeFrequencies {
            value = value.rounded()
        }
        c.parameters[keyPath: keyPath][channel] = value
        draft = .cosine(cosineColoring: c)
    }

    /// Restrict the frequencies of a cosine coloring to whole numbers. Rounds the current frequencies.
    func setCosineWholeFrequencies(_ whole: Bool) {
        cosineWholeFrequencies = whole
        guard whole, case .cosine(var c)? = draft else { return }
        c.parameters.frequency = c.parameters.frequency.rounded(.toNearestOrAwayFromZero)
        draft = .cosine(cosineColoring: c)
    }

    // LCH tables

    /// Change a LCH parameter
    func setLCHParameter(_ keyPath: WritableKeyPath<LCHParameters, Double>, value: Double) {
        guard case .lch(var c)? = draft else { return }
        c.parameters[keyPath: keyPath] = value
        _ = c.resize(colorCount: c.numberOfColors)
        draft = .lch(lchColorTable: c)
    }

}

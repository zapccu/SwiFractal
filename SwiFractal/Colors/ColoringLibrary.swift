//
//  ColoringLibrary.swift
//  SwiFractal
//
//  Created by Dirk Braner on 19.12.26.
//

import Foundation
import Observation


///
/// Source of a coloring
///
enum ColoringSource: Sendable {
    case builtIn        // Predefined coloring, read only
    case user           // User defined coloring, stored in the colorings file
    case preset         // Coloring of the current preset or of imported fractal parameters
}

///
/// Coloring with the name, under which it is selectable
///
struct NamedColoring: Equatable, Sendable {
    let name: String
    let coloring: EnumColoring
}

///
/// Errors of the coloring library
///
enum ColoringLibraryError: LocalizedError {
    case emptyName
    case duplicateName(String)
    case readOnly(String)
    case notFound(String)
    case noStorage
    case invalidFile(String)

    var errorDescription: String? {
        switch self {
        case .emptyName: return "The coloring needs a name."
        case .duplicateName(let name): return "A coloring named \"\(name)\" already exists."
        case .readOnly(let name): return "The coloring \"\(name)\" is predefined and can't be changed."
        case .notFound(let name): return "The coloring \"\(name)\" doesn't exist."
        case .noStorage: return "The folder for user colorings couldn't be created."
        case .invalidFile(let reason): return "The colorings file couldn't be read: \(reason)"
        }
    }
}

///
/// Format of the colorings file
///
/// ```
/// { "version": 1, "colorings": [ <EnumColoring>, ... ] }
/// ```
///
struct ColoringFile: Encodable {

    /// Current file format version
    static let currentVersion = 1

    var version: Int = Self.currentVersion
    var colorings: [EnumColoring]
}

///
/// Decodes the colorings file. Entries that can't be decoded are skipped, so one damaged entry
/// doesn't make all other colorings unavailable.
///
private struct LossyColoringFile: Decodable {

    private struct LossyColoring: Decodable {
        let value: EnumColoring?
        init(from decoder: Decoder) throws {
            value = try? EnumColoring(from: decoder)
        }
    }

    let version: Int
    let colorings: [EnumColoring]
    let skipped: Int

    enum CodingKeys: String, CodingKey { case version, colorings }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decodeIfPresent(Int.self, forKey: .version) ?? 1
        let entries = try container.decode([LossyColoring].self, forKey: .colorings)
        colorings = entries.compactMap(\.value)
        skipped = entries.count - colorings.count
    }
}

///
/// Library of all selectable colorings
///
/// Contains the built-in colorings (read only), the user defined colorings and the coloring of the
/// current preset. User defined colorings are stored in the file *Colorings.json* in the application
/// support folder of the app (inside the sandbox container). The file is loaded at program start
/// and written on every change of the user colorings.
///
/// The color editor can show a coloring, which is being edited, on the current fractal (live
/// coloring). Views showing a fractal observe `liveRevision` and apply `liveColoring`.
///
@Observable
@MainActor
final class ColoringLibrary {

    static let shared = ColoringLibrary()

    /// Name of the colorings file
    nonisolated static let fileName = "Colorings.json"

    /// URL of the colorings file. Nil if the application support folder isn't available.
    let fileURL: URL?

    /// User defined colorings, sorted by name
    private(set) var userColorings: [EnumColoring] = []

    /// Coloring of the current preset or imported parameters, if it is neither built-in nor user defined.
    /// There is only one such entry: a new preset replaces the coloring of the previous one.
    private(set) var presetColoring: NamedColoring? = nil

    /// Coloring currently edited in the color editor and shown on the fractal. Nil if none.
    private(set) var liveColoring: NamedColoring? = nil

    /// Incremented each time the live coloring is set. Observed by the views showing a fractal.
    private(set) var liveRevision: Int = 0

    /// Name of the coloring of the current fractal. Set by the main window, used by the color editor
    /// to preselect the coloring.
    var activeColoringName: String? = nil

    /// Error message of the last load operation or nil
    private(set) var loadError: String? = nil

    /// The file couldn't be read completely. It's backed up before it's overwritten the first time.
    private var needsBackup = false

    /// Initialize library and load user colorings
    /// - Parameter fileURL: URL of colorings file. Default = *Colorings.json* in the application support folder
    init(fileURL: URL? = ColoringLibrary.defaultFileURL()) {
        self.fileURL = fileURL
        load()
    }

    /// Return URL of the colorings file in the application support folder. Creates the folder if necessary.
    nonisolated static func defaultFileURL() -> URL? {
        guard let base = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ) else { return nil }
        let folder = base.appendingPathComponent("SwiFractal", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return folder.appendingPathComponent(fileName)
    }

    //
    // Queries
    //

    /// Built-in colorings
    var builtInColorings: [String: EnumColoring] { FractalAppData.builtInColorings }

    /// Names of the user colorings, sorted
    var userColoringNames: [String] { userColorings.map(\.name) }

    /// Names of the built-in colorings, sorted
    var builtInColoringNames: [String] { builtInColorings.keys.sorted() }

    /// Name of the preset coloring, if it is selectable (not shadowed by a built-in or user coloring)
    var presetColoringName: String? {
        guard let presetColoring, source(of: presetColoring.name) == .preset else { return nil }
        return presetColoring.name
    }

    /// Names of all selectable colorings: preset coloring, user colorings, built-in colorings
    var allNames: [String] {
        (presetColoringName.map { [$0] } ?? []) + userColoringNames + builtInColoringNames
    }

    /// Return source of a coloring. Built-in colorings shadow user colorings, user colorings shadow the preset coloring.
    /// - Parameter name: Name of coloring
    /// - Returns: Source or nil if there is no coloring with this name
    func source(of name: String) -> ColoringSource? {
        if builtInColorings[name] != nil { return .builtIn }
        if userColorings.contains(where: { $0.name == name }) { return .user }
        if presetColoring?.name == name { return .preset }
        return nil
    }

    /// Return stored coloring by name, ignoring the live coloring of the editor
    /// - Parameter name: Name of coloring
    /// - Returns: Coloring or nil
    func storedColoring(named name: String) -> EnumColoring? {
        if let coloring = builtInColorings[name] { return coloring }
        if let coloring = userColorings.first(where: { $0.name == name }) { return coloring }
        if let presetColoring, presetColoring.name == name { return presetColoring.coloring }
        return nil
    }

    /// Return coloring by name. The live coloring of the color editor has priority, so that selecting it
    /// in the main window shows the edited version.
    /// - Parameter name: Name of coloring
    /// - Returns: Coloring or nil
    func coloring(named name: String) -> EnumColoring? {
        if let liveColoring, liveColoring.name == name { return liveColoring.coloring }
        return storedColoring(named: name)
    }

    /// Return true if a name is free for a user coloring
    /// - Parameters:
    ///   - name: Name to check
    ///   - excluding: Name of the user coloring which is renamed, or nil
    func isNameAvailable(_ name: String, excluding: String? = nil) -> Bool {
        if name == excluding { return true }
        if builtInColorings[name] != nil { return false }
        return !userColorings.contains { $0.name == name }
    }

    /// Return a name, which isn't used by a built-in or user coloring
    /// - Parameter base: Preferred name
    /// - Returns: *base* or *base 2*, *base 3*, ...
    func uniqueName(_ base: String) -> String {
        let base = base.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Coloring" : base
        if isNameAvailable(base) { return base }
        var n = 2
        while !isNameAvailable("\(base) \(n)") { n += 1 }
        return "\(base) \(n)"
    }

    //
    // Preset coloring and live coloring
    //

    /// Set the coloring of a preset or of imported parameters.
    /// Built-in and user colorings are not changed. Any other coloring replaces the previous preset coloring.
    /// - Parameters:
    ///   - coloring: Coloring object
    ///   - name: Name of coloring. Default = name of coloring object
    func setPresetColoring(_ coloring: EnumColoring, name: String = "") {
        let name = name.isEmpty ? coloring.name : name
        guard source(of: name) == nil || source(of: name) == .preset else { return }
        presetColoring = NamedColoring(name: name, coloring: coloring)
    }

    /// Set or clear the coloring, which is shown on the current fractal while editing
    /// - Parameter coloring: Coloring or nil
    func setLiveColoring(_ coloring: EnumColoring?) {
        liveColoring = coloring.map { NamedColoring(name: $0.name, coloring: $0) }
        if coloring != nil { liveRevision &+= 1 }
    }

    //
    // Changing user colorings
    //

    /// Save a user coloring. Creates a new coloring or replaces an existing one.
    /// - Parameters:
    ///   - coloring: Coloring. The name of the coloring is used as the key.
    ///   - oldName: Name of the user coloring which is replaced (renaming), or nil for a new coloring
    func save(_ coloring: EnumColoring, replacing oldName: String?) throws {
        let name = coloring.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw ColoringLibraryError.emptyName }
        if builtInColorings[name] != nil { throw ColoringLibraryError.readOnly(name) }
        guard isNameAvailable(name, excluding: oldName) else { throw ColoringLibraryError.duplicateName(name) }
        if let oldName, builtInColorings[oldName] != nil { throw ColoringLibraryError.readOnly(oldName) }

        var colorings = userColorings
        if let oldName { colorings.removeAll { $0.name == oldName } }
        colorings.append(coloring.renamed(name))
        try write(colorings)
    }

    /// Delete a user coloring
    /// - Parameter name: Name of coloring
    func delete(named name: String) throws {
        guard source(of: name) == .user else {
            throw builtInColorings[name] != nil ? ColoringLibraryError.readOnly(name) : ColoringLibraryError.notFound(name)
        }
        try write(userColorings.filter { $0.name != name })
    }

    /// Import colorings from a file in the colorings file format. Colorings with names already in use
    /// get a unique name.
    /// - Parameter url: URL of file
    /// - Returns: Number of imported colorings
    @discardableResult
    func importColorings(from url: URL) throws -> Int {
        let data = try Data(contentsOf: url)
        let file: LossyColoringFile
        do {
            file = try JSONDecoder().decode(LossyColoringFile.self, from: data)
        } catch {
            throw ColoringLibraryError.invalidFile(error.localizedDescription)
        }

        try write(userColorings + withUniqueNames(file.colorings, existing: userColorings))
        return file.colorings.count
    }

    /// Rename colorings, whose names are used by built-in colorings, by existing colorings or by another
    /// coloring of the list
    /// - Parameters:
    ///   - colorings: Colorings to check
    ///   - existing: Colorings whose names are kept
    /// - Returns: Colorings with unique names
    private func withUniqueNames(_ colorings: [EnumColoring], existing: [EnumColoring]) -> [EnumColoring] {
        var names = Set(existing.map(\.name)).union(builtInColorings.keys)
        return colorings.map { coloring in
            var name = coloring.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty { name = "Coloring" }
            if names.contains(name) {
                var n = 2
                while names.contains("\(name) \(n)") { n += 1 }
                name = "\(name) \(n)"
            }
            names.insert(name)
            return name == coloring.name ? coloring : coloring.renamed(name)
        }
    }
    
    /// Return all user colorings as JSON string in the colorings file format
    func exportJSONString() throws -> String {
        String(decoding: try Self.encode(userColorings), as: UTF8.self)
    }

    //
    // File I/O
    //

    /// Load user colorings from file. A missing file means: no user colorings.
    func load() {
        loadError = nil
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else {
            userColorings = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let file = try JSONDecoder().decode(LossyColoringFile.self, from: data)
            userColorings = Self.sorted(withUniqueNames(file.colorings, existing: []))
            if file.skipped > 0 {
                needsBackup = true
                loadError = "\(file.skipped) coloring(s) in \(Self.fileName) couldn't be read and were skipped."
            }
            if file.version > ColoringFile.currentVersion {
                needsBackup = true
                loadError = "\(Self.fileName) was written by a newer version of SwiFractal."
            }
        } catch {
            userColorings = []
            needsBackup = true
            loadError = ColoringLibraryError.invalidFile(error.localizedDescription).errorDescription
        }
    }

    /// Write user colorings to file and update the library
    /// - Parameter colorings: All user colorings
    private func write(_ colorings: [EnumColoring]) throws {
        guard let fileURL else { throw ColoringLibraryError.noStorage }
        let sortedColorings = Self.sorted(colorings)
        let data = try Self.encode(sortedColorings)

        // Keep a file, which couldn't be read completely, as backup
        if needsBackup && FileManager.default.fileExists(atPath: fileURL.path) {
            let backupURL = fileURL.deletingPathExtension().appendingPathExtension("backup.json")
            try? FileManager.default.removeItem(at: backupURL)
            try FileManager.default.copyItem(at: fileURL, to: backupURL)
        }
        needsBackup = false

        try data.write(to: fileURL, options: .atomic)
        userColorings = sortedColorings
    }

    /// Encode colorings in the colorings file format
    private static func encode(_ colorings: [EnumColoring]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(ColoringFile(colorings: colorings))
    }

    /// Sort colorings by name
    private static func sorted(_ colorings: [EnumColoring]) -> [EnumColoring] {
        colorings.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

}


///
/// Helpers for the coloring wrapper
///
extension EnumColoring {

    /// Kind of coloring
    enum Kind: String, CaseIterable, Identifiable {
        case smooth = "Color points"
        case sine = "Sine"
        case cosine = "Cosine"
        case lch = "LCH"

        var id: String { rawValue }
    }

    /// Kind of coloring
    var kind: Kind {
        switch self {
        case .smooth: return .smooth
        case .sine: return .sine
        case .cosine: return .cosine
        case .lch: return .lch
        }
    }

    /// Name of coloring
    var name: String { coloringType.name }

    /// True if the coloring is a color table with an adjustable number of colors
    var hasColorCount: Bool { kind != .cosine }

    /// Return a copy with another name
    /// - Parameter name: New name
    /// - Returns: Renamed coloring
    func renamed(_ name: String) -> EnumColoring {
        switch self {
        case .smooth(var c): c.name = name; return .smooth(smoothColorTable: c)
        case .sine(var c): c.name = name; return .sine(sineColorTable: c)
        case .cosine(var c): c.name = name; return .cosine(cosineColoring: c)
        case .lch(var c): c.name = name; return .lch(lchColorTable: c)
        }
    }

    /// Default color
    var defColor: RGBAColor {
        get { coloringType.defColor }
        set {
            switch self {
            case .smooth(var c): c.defColor = newValue; self = .smooth(smoothColorTable: c)
            case .sine(var c): c.defColor = newValue; self = .sine(sineColorTable: c)
            case .cosine(var c): c.defColor = newValue; self = .cosine(cosineColoring: c)
            case .lch(var c): c.defColor = newValue; self = .lch(lchColorTable: c)
            }
        }
    }

    /// Filament color
    var filamentColor: RGBAColor {
        get { coloringType.filamentColor }
        set {
            switch self {
            case .smooth(var c): c.filamentColor = newValue; self = .smooth(smoothColorTable: c)
            case .sine(var c): c.filamentColor = newValue; self = .sine(sineColorTable: c)
            case .cosine(var c): c.filamentColor = newValue; self = .cosine(cosineColoring: c)
            case .lch(var c): c.filamentColor = newValue; self = .lch(lchColorTable: c)
            }
        }
    }

    /// Number of colors of a color table. 0 for calculated colorings.
    var colorCount: Int {
        get {
            switch self {
            case .smooth(let c): return c.numberOfColors
            case .sine(let c): return c.numberOfColors
            case .cosine: return 0
            case .lch(let c): return c.numberOfColors
            }
        }
        set {
            switch self {
            case .smooth(var c): _ = c.resize(colorCount: newValue); self = .smooth(smoothColorTable: c)
            case .sine(var c): _ = c.resize(colorCount: newValue); self = .sine(sineColorTable: c)
            case .cosine: break
            case .lch(var c): _ = c.resize(colorCount: newValue); self = .lch(lchColorTable: c)
            }
        }
    }

    /// Template for a new coloring
    /// - Parameters:
    ///   - kind: Kind of coloring
    ///   - name: Name of coloring
    /// - Returns: Coloring
    static func template(_ kind: Kind, name: String) -> EnumColoring {
        let filament = RGBAColor(0.8, 0.9, 1.0)
        switch kind {
        case .smooth:
            return .smooth(smoothColorTable: ColorTableSmooth(
                name, colorPoints: [RGBAColor(0.0, 0.03, 0.4), .white, RGBAColor(1.0, 0.67, 0.0), RGBAColor(0.0, 0.03, 0.4)],
                colorCount: 1024, defColor: .black, filamentColor: filament))
        case .sine:
            return .sine(sineColorTable: ColorTableSine(
                name, thetas: [0.85, 0.0, 0.15], colorCount: 1024, defColor: .black, filamentColor: filament))
        case .cosine:
            return .cosine(cosineColoring: CosineColoring(
                name, offset: SIMD3<Float>(0.5, 0.5, 0.5), amplitude: SIMD3<Float>(0.5, 0.5, 0.5),
                frequency: SIMD3<Float>(1.0, 1.0, 1.0), phase: SIMD3<Float>(0.0, 0.33, 0.67), defColor: .black, filamentColor: filament))
        case .lch:
            return .lch(lchColorTable: ColorTableLCH(
                name, parameters: LCHParameters(
                    lumMin: 0.0, lumRange: 75.0, lumExponent: 1.0,
                    satBase: 28.0, satRange: 75.0, satExponent: 1.0,
                    hueStart: 0.0, hueRange: 360.0, hueExponent: 1.5),
                colorCount: 2048, defColor: .black, filamentColor: filament))
        }
    }
}

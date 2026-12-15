//
//  Presets.swift
//  SwiFractal
//
//  Created by Dirk Braner on 02.04.26.
//

import Foundation


///
/// Fractal parameter preset
///
/// Presets are JSON files in the folder *Presets* (bundle resources), named `<order>-<name>.preset.json`.
/// The format is the export format of a fractal (compatible to exportJSONString()), so a new preset
/// can be created by exporting the parameters and copying the file into the folder.
///
struct FractalPreset: Sendable {
    let name: String            // Name of preset (parameters.name)
    let kind: FractalKindID     // Fractal type
    let json: Data              // Export JSON
}

///
/// Loading of presets from bundle resources. Main actor, because importing a fractal is main actor isolated
///
@MainActor
enum PresetStore {
    
    /// File name suffix of preset files
    static let fileSuffix = ".preset.json"
    
    /// All presets, sorted by file name. Loaded and validated once on first access.
    static let presets: [FractalPreset] = load(bundle: .main)
    
    /// Return presets of a fractal type
    static func presets(for kind: FractalKindID) -> [FractalPreset] {
        presets.filter { $0.kind == kind }
    }
    
    /// Load and validate all preset files of a bundle.
    /// Every preset is imported once, so invalid values (e.g. unknown enum cases) are detected here.
    /// Invalid presets are reported and skipped.
    /// - Parameter bundle: Bundle with preset files
    /// - Returns: Valid presets sorted by file name
    static func load(bundle: Bundle) -> [FractalPreset] {
        let urls = (bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .filter { $0.lastPathComponent.hasSuffix(fileSuffix) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        
        var presets: [FractalPreset] = []
        for url in urls {
            do {
                let data = try Data(contentsOf: url)
                let header = try JSONDecoder().decode(FractalExportHeader.self, from: data)
                guard let kind = FractalKindID(rawValue: header.fractalType) else {
                    throw FractalIOError.unknownType(header.fractalType)
                }
                let name = try JSONDecoder().decode(PresetName.self, from: data).parameters.name
                
                // Validate the complete preset
                _ = try FractalRegistry.importJSON(from: data)
                
                presets.append(FractalPreset(name: name, kind: kind, json: data))
            }
            catch {
                print("Error: invalid preset \(url.lastPathComponent): \(error)")
            }
        }
        
        if presets.isEmpty {
            print("Error: no presets found in bundle")
        }
        return presets
    }
    
    /// Name of a preset in the JSON data
    private struct PresetName: Decodable {
        struct Parameters: Decodable { let name: String }
        let parameters: Parameters
    }
}

//
// Parameter presets
//
extension FractalController {
    
    /// Apply new preset by importing JSON definition
    /// - Parameters:
    ///   - preset: Fractal parameter preset
    ///   - fit: Aspect ratio mode. Default = .ignoreAspectRatio
    func applyPreset(preset: FractalPreset, fit: AspectRatioMode = .ignoreAspectRatio) {
        do {
            let kind = try FractalRegistry.importJSON(from: preset.json)
            setFractal(kind: kind, fit: fit)
            
            // Presets are stored with Double precision. Switch to arbitrary precision,
            // if the area requires it (deep zoom presets)
            // (applyNewParameters() resets the resolution, keep the one set by fit)
            let (strategy, _) = dimensions.renderStrategy(resolution: resolution)
            if strategy != .double {
                let fittedResolution = resolution
                applyNewParameters()
                resolution = fittedResolution
            }
        }
        catch {
            debugPrint("Error applying preset \(preset.name): \(error)")
        }
    }
    
    /// Apply preset specified by name by importing JSON definition
    /// - Parameters:
    ///   - preset: Name of fractal parameter preset
    ///   - fit: Aspect ratio mode. Default = .ignoreAspectRatio
    func applyPreset(name: String, fit: AspectRatioMode = .ignoreAspectRatio) {
        debugPrint("Applying preset: \(name)")
        guard let preset = PresetStore.presets.first(where: { $0.name == name }) else {
            debugPrint("Preset \(name) not found")
            return
        }
        applyPreset(preset: preset, fit: fit)
    }
    
}

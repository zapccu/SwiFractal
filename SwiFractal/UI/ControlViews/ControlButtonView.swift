//
//  ButtonView.swift
//  SwiFractal
//
//  Created by Dirk Braner on 23.03.26.
//

import SwiftUI
import SwiftMPx


///
/// View containing the control buttons
///
/// - Parameters:
///   - controller: FractalController
///
struct ControlButtonView: View {
    @Environment(AppSettings.self) private var settings

    let controller: FractalController   // Fractal controller
    
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var exportDocument = FractalJSONDocument(jsonString: "")
    @State private var showError = false
    @State private var errorMessage = ""
    
    var body: some View {
        GroupBox(label: Text("Actions").foregroundStyle(.blue).font(.headline))  {
            VStack(alignment: .leading) {
                HStack(spacing: 5) {
                    // Button "Apply"
                    Button(action: {
                        if controller.selection.areaSelected {
                            // Zoom into selected area
                            controller.zoomArea()
                        }
                        else if controller.selection.pointSelected {
                            // Create Juliaset
                        }
                        controller.applyNewParameters()
                    }) {
                        Image(systemName: "app.badge.checkmark").font(.title)
                    }
                    .disabled(!controller.parametersChanged && !controller.selection.anySelected)
                    .help("Apply current dimensions")
                    
                    // Button "Undo"
                    Button(action: {
                        if controller.selection.anySelected {
                            // Reset selection
                            controller.selection.reset()
                        }
                        else {
                            // Undo last parameter change
                            controller.undo()
                        }
                    }) {
                        Image(systemName: "arrow.uturn.backward").font(.title)
                    }
                    .disabled(!controller.parametersChanged && !controller.selection.anySelected)
                    .help("Undo last change")
                    
                    // Reset
                    Button(action: {
                        controller.reset()
                    }) {
                        Image(systemName: "delete.left").font(.title)
                    }
                    .disabled(controller.fractal.versionsCount < 2)
                    .help("Reset to default parameters")
                    
                    // Draw fractal
                    Button(action: {
                        controller.applyNewParameters()
                        controller.startDrawing()
                    }) {
                        Image(systemName: "scribble").font(.title)
                    }
                    .disabled(controller.isCalculating)
                    .help("Draw fractal")
                    
                    // Stop calculation
                    Button(action: {
                        controller.stopDrawing()
                    }) {
                        Image(systemName: "stop.fill").font(.title)
                    }
                    .disabled(!controller.isCalculating)
                    .help("Stop drawing")
                    
                    // Toggle Julia set selection mode
                    Button(action: {
                        controller.toggleJuliaSelectionMode()
                    }) {
                        Image(systemName: controller.isJuliaSelectionMode ? "j.square.fill" : "j.square").font(.title)
                    }
                    .keyboardShortcut("j", modifiers: [])
                    .disabled(!controller.canToggleJuliaSelectionMode)
                    .help(controller.isJuliaSelectionMode
                          ? "Exit Julia set selection mode (J)"
                          : "Select Julia set from Mandelbrot set (J)")
                }

                //
                // File export/import
                //
                HStack(spacing: 5) {
                    // Export fractal parameters to JSON file
                    Button(action: {
                        do {
                            exportDocument = FractalJSONDocument(jsonString: try controller.kind.exportJSONString())
                            isExporting = true
                        } catch {
                            present(error)
                        }
                    }) {
                        Image(systemName: "arrow.down.square").font(.title)
                    }.help("Export fractal parameters to JSON file")

                    // Import fractal parameters from JSON file
                    Button(action: {
                        isImporting = true
                    }) {
                        Image(systemName: "arrow.up.right.square").font(.title)
                    }.help("Import fractal parameters from JSON file")
                }
                .fileExporter(
                    isPresented: $isExporting, document: exportDocument, contentType: .json, defaultFilename: "fractal"
                ) { result in
                    if case .failure(let error) = result { present(error) }
                }
                .fileImporter(
                    isPresented: $isImporting, allowedContentTypes: [.json]
                ) { result in
                    switch result {
                    case .success(let url):
                        importFractal(from: url)
                    case .failure(let error):
                        present(error)
                    }
                }
                .alert("Error", isPresented: $showError) {
                    Button("OK") { }
                } message: {
                    Text(errorMessage)
                }
            }
        }.padding([.top], 10)
    }
    
    private func importFractal(from url: URL) {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }

        do {
            let kind = try FractalRegistry.importJSON(from: url)
            controller.setFractal(kind: kind)
        } catch {
            present(error)
        }
    }

    private func present(_ error: Error) {
        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        showError = true
    }
}

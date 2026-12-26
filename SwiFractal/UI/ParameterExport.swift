//
//  ParameterExport.swift
//  SwiFractal
//
//  Menu commands and file dialogs for exporting and importing fractal parameters (JSON)
//

import SwiftUI
import UniformTypeIdentifiers


///
/// Menu item "Import Parameters…"
///
/// Imports fractal parameters into the focused window. Disabled if no fractal window is focused.
///
struct ImportParametersButton: View {
    @FocusedValue(FractalController.self) private var controller
    
    var body: some View {
        Button("Import Parameters…") {
            controller?.isImportingParameters = true
        }
        .disabled(controller == nil)
    }
}

///
/// Menu item "Export Parameters…"
///
/// Exports the fractal parameters of the focused window. Disabled if no fractal window is focused.
///
struct ExportParametersButton: View {
    @FocusedValue(FractalController.self) private var controller
    
    var body: some View {
        Button("Export Parameters…") {
            controller?.exportParameters()
        }
        .disabled(controller == nil)
    }
}

///
/// File dialogs for the export and import of fractal parameters
///
private struct ParameterFileDialogs: ViewModifier {
    @Bindable var controller: FractalController
    
    @State private var showError = false
    @State private var errorMessage = ""
    
    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: $controller.isExportingParameters, document: controller.exportedParameters,
                contentType: .json, defaultFilename: "fractal"
            ) { result in
                if case .failure(let error) = result { present(error) }
            }
            .fileImporter(
                isPresented: $controller.isImportingParameters, allowedContentTypes: [.json]
            ) { result in
                switch result {
                case .success(let url):
                    importParameters(from: url)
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
    
    private func importParameters(from url: URL) {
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

extension View {
    /// Attach the file dialogs for the export and import of fractal parameters
    func parameterFileDialogs(controller: FractalController) -> some View {
        modifier(ParameterFileDialogs(controller: controller))
    }
}

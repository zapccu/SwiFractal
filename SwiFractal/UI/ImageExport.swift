//
//  ImageExport.swift
//  SwiFractal
//
//  Menu command and save dialog for exporting the current image
//

import SwiftUI
import UniformTypeIdentifiers


///
/// Menu item "Export Image…"
///
/// Exports the image of the focused window. Disabled if no fractal window is focused
/// or if it doesn't contain an image.
///
struct ExportImageButton: View {
    @FocusedValue(FractalController.self) private var controller
    
    var body: some View {
        Button("Export Image…") {
            controller?.exportImage()
        }
        .disabled(controller?.image == nil)
    }
}

///
/// Save dialog for the image export, opened by FractalController.exportImage()
///
private struct ImageExporter: ViewModifier {
    @Bindable var controller: FractalController
    
    @State private var showError = false
    @State private var errorMessage = ""
    
    func body(content: Content) -> some View {
        content
            .fileExporter(
                isPresented: $controller.isExportingImage, document: controller.exportedImage,
                contentType: .png, defaultFilename: controller.isMandelbrot ? "Mandelbrot" : "Julia"
            ) { result in
                switch result {
                case .success:
                    ToastCenter.shared.show("Image exported", systemImage: "checkmark.circle.fill")
                case .failure(let error):
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
            .alert("Error", isPresented: $showError) {
                Button("OK") { }
            } message: {
                Text(errorMessage)
            }
    }
}

extension View {
    /// Attach the save dialog for the image export
    func imageExporter(controller: FractalController) -> some View {
        modifier(ImageExporter(controller: controller))
    }
}

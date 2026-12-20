//
//  JuliaPreviewView.swift
//  SwiFractal
//
//  Created by Dirk Braner on 18.12.26.
//

import SwiftUI


///
/// Julia set preview
///
/// Shown in the top right corner of the drawing view while Julia set selection mode is active
///
struct JuliaPreviewView: View {

    var controller: FractalController

    var body: some View {
        VStack(spacing: 4) {
            ZStack {
                Color.black
                if let cgImage = controller.juliaPreviewImage {
                    Image(cgImage, scale: 1, label: Text("Julia set preview"))
                        .resizable()
                        .interpolation(.high)
                }
                else {
                    Text("Move the mouse over\nthe Mandelbrot set")
                        .multilineTextAlignment(.center)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(width: FractalController.juliaPreviewSize.width,
                   height: FractalController.juliaPreviewSize.height)

            Text(controller.juliaPreviewPoint.isEmpty ? "Julia set" : "C: \(controller.juliaPreviewPoint)")
                .font(.caption.monospacedDigit())
                .lineLimit(1)
                .truncationMode(.middle)
            Text("Click to select · J to exit")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(width: FractalController.juliaPreviewSize.width)
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.4), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 6)
        .padding(10)
        // Mouse events are handled by the selection view below
        .allowsHitTesting(false)
    }
}

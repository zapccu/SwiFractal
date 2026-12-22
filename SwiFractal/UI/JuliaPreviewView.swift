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
/// Replaces the fractal parameters in the control view while Julia set selection mode is active,
/// so the preview doesn't hide parts of the Mandelbrot set (issue #98).
/// Shows the Julia set at the mouse position and the corresponding Julia point.
///
struct JuliaPreviewView: View {

    var controller: FractalController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            //
            // Preview image
            //
            GroupBox(label: Text("Julia set preview").foregroundStyle(.blue).font(.headline)) {
                VStack(spacing: 6) {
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
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                    .frame(width: FractalController.juliaPreviewSize.width,
                           height: FractalController.juliaPreviewSize.height)
                    .clipShape(RoundedRectangle(cornerRadius: 4))

                    Text("Click to select · J to exit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
            }

            //
            // Julia point at the mouse position
            //
            GroupBox(label: Text("Juliaset point").foregroundStyle(.blue).font(.headline)) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("Real")
                        PointField(value: controller.juliaPreviewPointX)
                    }
                    GridRow {
                        Text("Imag")
                        PointField(value: controller.juliaPreviewPointY)
                    }
                }.padding(.horizontal, 5)
            }
        }
        .padding([.top, .leading], 10)
    }
}

///
/// Read-only text field for a coordinate of the Julia point.
/// The value follows the mouse, so it can't be edited, but it can be selected and copied.
///
private struct PointField: View {

    let value: String

    var body: some View {
        Text(value.isEmpty ? " " : value)
            .font(.body.monospacedDigit())
            .lineLimit(1)
            .truncationMode(.tail)
            .textSelection(.enabled)
            .help(value)
            .padding(.horizontal, 4)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color(nsColor: .separatorColor), lineWidth: 1))
    }
}

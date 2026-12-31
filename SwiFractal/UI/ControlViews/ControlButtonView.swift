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
                        if controller.parametersChanged {
                            controller.applyNewParameters()
                        }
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
                }
                HStack {
                    Button(action: {
                        controller.isZoomByClickMode.toggle()
                        if !controller.isZoomByClickMode {
                            controller.selection.reset()
                        }
                    }) {
                        Image(systemName: controller.isZoomByClickMode ? "z.square.fill" : "z.square").font(.title)
                    }
                    .keyboardShortcut("z", modifiers: [])
                    .disabled(!controller.canToggleZoomByClickMode)
                    .help(controller.isZoomByClickMode
                          ? "Exit zoom by click mode (Z)"
                          : "Zoom by clicking on a point (Z)"
                    )
                    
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
                          : "Select Julia set from Mandelbrot set (J)"
                    )
                }
            }
        }.padding([.top, .horizontal], 10)
    }
}

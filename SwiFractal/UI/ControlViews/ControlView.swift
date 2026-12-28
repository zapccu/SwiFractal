//
//  ControlView.swift
//  SwiFractal
//
//  Created by Dirk Braner on 22.03.26.
//

import SwiftUI
import SwiftMPx


struct ControlView: View {

    let controller: FractalController

    @State var linkResolution: Bool = true

    /// Binding for FractalController
    var bController: Bindable<FractalController> {
        Bindable(controller)
    }
    
    // Only UI changes of width will change the controller resolution
    private var width: Binding<CGFloat> {
        Binding(
            get: { controller.resolution.width },
            set: { newValue in
                let delta = newValue - controller.resolution.width
                setResolution(width: newValue, height: controller.resolution.height + (linkResolution ? delta : 0))
            }
        )
    }
   
    // Only UI changes of height will change the controller resolution
    private var height: Binding<CGFloat> {
        Binding(
            get: { controller.resolution.height },
            set: { newValue in
                let delta = newValue - controller.resolution.height
                setResolution(width: controller.resolution.width + (linkResolution ? delta : 0), height: newValue)
            }
        )
    }
    
    /// Set image resolution. Both values are limited to the allowed range, because a large change
    /// of one value could move the linked value out of range (or even below zero)
    private func setResolution(width: CGFloat, height: CGFloat) {
        let range = FractalAppData.imageSizeRange
        controller.resolution = CGSize(
            width: min(max(width, range.lowerBound), range.upperBound),
            height: min(max(height, range.lowerBound), range.upperBound)
        )
    }
    
    var body: some View {
        VStack(alignment: .leading) {
            // Buttons (non scrollable)
            ControlButtonView(controller: controller)
            
            // Parameters (scrollable)
            ScrollView([.vertical]) {
                //
                // Resolution
                //
                GroupBox(label: Text("Resolution").foregroundStyle(.blue).font(.headline)) {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                        GridRow {
                            PixelInput("Width", value: width, range: FractalAppData.imageSizeRange, step: 50)
                            PixelInput("Height", value: height, range: FractalAppData.imageSizeRange, step: 50)
                            Spacer()
                        }
                        GridRow {
                            Toggle(isOn: $linkResolution) { Text("Link width and height") }
                                .gridCellColumns(2)
                        }
                        GridRow {
                            Toggle("Spherical", isOn: bController.isSphericalDisplay)
                        }
                        GridRow {
                            Text("Method")
                            CasePicker(selection: bController.calculationMethod, width: 150)
                        }
                    }.padding(.horizontal, 5)
                }.padding([.top, .horizontal], 5)

                if controller.isJuliaSelectionMode {
                    // Julia set selection mode: the preview replaces the fractal parameters
                    JuliaPreviewView(controller: controller)
                }
                else {
                    switch controller.kind {
                    case .mandelbrotDP(let f):
                        ControlParameterView(controller: controller, fractal: f)
                    case .mandelbrotAP(let f):
                        ControlParameterView(controller: controller, fractal: f)
                    case .juliaDP(let f):
                        ControlParameterView(controller: controller, fractal: f)
                    case .juliaAP(let f):
                        ControlParameterView(controller: controller, fractal: f)
                    }
                }

            }
        }
    }
}

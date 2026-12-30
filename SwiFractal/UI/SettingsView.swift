//
//  SettingsView 2.swift
//  SwiFractal
//
//  Created by Dirk Braner on 04.08.26.
//

import SwiftUI


///
/// Application settings view
///
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    
    let maxCoreCount: Int = ProcessInfo.processInfo.activeProcessorCount
    
    var body: some View {
        @Bindable var settings = settings   // create local $-Bindings

        VStack(alignment: .leading) {
            
            GroupBox(label: Text("Computing").foregroundStyle(.blue).font(.headline)) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("CPU Count")
                        Stepper("\(settings.cpuCount) cores", value: $settings.cpuCount, in: 1...maxCoreCount)
                    }
                    GridRow {
                        Text("CPU Oversubscription")
                        Stepper("\(settings.oversubscription)", value: $settings.oversubscription, in: 1...4)
                    }
                    GridRow {
                        Toggle(isOn: $settings.useSeriesApproximation) { Text("Use series approximation") }
                            .gridCellColumns(2)
                    }
                }.padding(.horizontal, 5)
            }.padding([.top], 10)
            
            GroupBox(label: Text("Drawing").foregroundStyle(.blue).font(.headline)) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("Image resolution")
                        PixelInput("Width", value: $settings.resolution.width, range: FractalAppData.imageSizeRange)
                        PixelInput("Height", value: $settings.resolution.height, range: FractalAppData.imageSizeRange)
                    }
                    GridRow {
                        // Span all columns, otherwise the label is squeezed into the first column
                        ColorPicker("Background color", selection: $settings.backgroundColor)
                            .gridCellColumns(3)
                    }
                }.padding(.horizontal, 5)
            }.padding([.top], 10)
            
            GroupBox(label: Text("Control").foregroundStyle(.blue).font(.headline)) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        Text("Zoom by click")
                        Stepper("\(settings.zoomByClickFactor) %", value: $settings.zoomByClickFactor, in: 2...80)
                    }
                }.padding(.horizontal, 5)
            }.padding([.top], 10)
        }
        // Always use the ideal size, so controls are not compressed when a value changes
        .fixedSize()
    }
}

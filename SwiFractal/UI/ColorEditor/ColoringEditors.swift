//
//  ColoringEditors.swift
//  SwiFractal
//
//  Created by Dirk Braner on 19.12.26.
//

import SwiftUI


#if os(macOS)
extension RGBAColor {
    /// Create color from SwiftUI color. The color is converted to sRGB and clamped to 0...1.
    init(color: Color) {
        let ns = NSColor(color).usingColorSpace(.sRGB) ?? .black
        func clamp(_ v: CGFloat) -> Float { Float(min(max(v, 0.0), 1.0)) }
        self.init(clamp(ns.redComponent), clamp(ns.greenComponent), clamp(ns.blueComponent), 1.0)
    }
}
#endif

///
/// Row of colors drawn as adjacent rectangles (no interpolation, shows the colors as they are)
///
struct PaletteStrip: View {
    let colors: [Color]

    var body: some View {
        Canvas { context, size in
            guard !colors.isEmpty else { return }
            let w = size.width / CGFloat(colors.count)
            for (i, color) in colors.enumerated() {
                // Overlap by 1 point to avoid hairline gaps
                context.fill(Path(CGRect(x: CGFloat(i) * w, y: 0, width: w + 1, height: size.height)), with: .color(color))
            }
        }
    }
}

///
/// Preview of a coloring
///
/// - Palette: the colors of the coloring from first to last
/// - In the image: the colors for 3 color cycles, as they are mapped to the iteration values
///   (non cyclic tables are passed through forth and back)
///
struct ColoringPreview: View {
    let coloring: EnumColoring

    /// Number of color cycles shown in the second strip
    static let cycles = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Palette").font(.caption).foregroundStyle(.secondary)
            PaletteStrip(colors: Self.paletteColors(coloring, maxCount: 512))
                .frame(height: 36)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            Text("In the image (\(Self.cycles) cycles)").font(.caption).foregroundStyle(.secondary)
            PaletteStrip(colors: Self.cycleColors(coloring, count: 600))
                .frame(height: 24)
                .clipShape(RoundedRectangle(cornerRadius: 4))

            HStack(spacing: 16) {
                swatch("Default", coloring.defColor)
                swatch("Filament", coloring.filamentColor)
                if coloring.hasColorCount {
                    Text("\((coloring.coloringType as? any ColorTable)?.count ?? 0) colors")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func swatch(_ label: String, _ color: RGBAColor) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color.color)
                .frame(width: 14, height: 14)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(.secondary.opacity(0.5)))
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Return the colors of a coloring from first to last
    /// - Parameters:
    ///   - coloring: Coloring
    ///   - maxCount: Maximum number of colors. Larger color tables are sampled.
    /// - Returns: Colors
    static func paletteColors(_ coloring: EnumColoring, maxCount: Int) -> [Color] {
        if let table = coloring.coloringType as? any ColorTable {
            let colors = table.colors
            guard colors.count > maxCount, maxCount > 1 else { return colors.map(\.color) }
            return (0..<maxCount).map { i in
                colors[i * (colors.count - 1) / (maxCount - 1)].color
            }
        }
        // Calculated coloring: one cycle
        return (0..<maxCount).map { i in
            coloring.getColor(t: Double(i) / Double(maxCount)).color
        }
    }

    /// Return the colors of several color cycles as used by the color mapper
    static func cycleColors(_ coloring: EnumColoring, count: Int) -> [Color] {
        (0..<count).map { i in
            let x = Double(i) / Double(count) * Double(cycles)
            return coloring.getColor(t: x - floor(x)).color
        }
    }
}

///
/// Slider row for a grid
///
@MainActor
private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double? = nil, format: String = "%.2f") -> some View {
    GridRow {
        Text(label)
        Group {
            if let step {
                Slider(value: value, in: range, step: step)
            }
            else {
                Slider(value: value, in: range)
            }
        }
        .frame(minWidth: 200)
        Text(String(format: format, value.wrappedValue))
            .monospacedDigit()
            .frame(width: 56, alignment: .trailing)
    }
}

///
/// Editor for color point tables
///
struct ColorPointsEditor: View {
    @Bindable var model: ColorEditorModel

    var body: some View {
        let points = model.visibleColorPoints
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(points.enumerated()), id: \.offset) { index, color in
                HStack {
                    Text("\(index + 1)").monospacedDigit().frame(width: 24, alignment: .trailing)
                    ColorPicker("", selection: Binding(
                        get: { color.color },
                        set: { model.setColorPoint(RGBAColor(color: $0), at: index) }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    Text(String(format: "#%02X%02X%02X",
                                Int((color.red * 255).rounded()), Int((color.green * 255).rounded()), Int((color.blue * 255).rounded())))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button { model.moveColorPoint(at: index, by: -1) } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                        .help("Move up")
                    Button { model.moveColorPoint(at: index, by: 1) } label: { Image(systemName: "chevron.down") }
                        .disabled(index == points.count - 1)
                        .help("Move down")
                    Button { model.insertColorPoint(after: index) } label: { Image(systemName: "plus") }
                        .help("Insert a color point after this one")
                    Button { model.deleteColorPoint(at: index) } label: { Image(systemName: "minus") }
                        .disabled(points.count <= 1)
                        .help("Delete color point")
                }
                .buttonStyle(.borderless)
            }
            if model.smoothCyclic, let first = points.first {
                HStack {
                    Text("\(points.count + 1)").monospacedDigit().frame(width: 24, alignment: .trailing)
                    RoundedRectangle(cornerRadius: 3).fill(first.color).frame(width: 38, height: 20)
                    Text("= color point 1 (cycle)").font(.caption).foregroundStyle(.secondary)
                }
            }
            Text("The colors between two color points are interpolated. The color points are evenly spaced.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

///
/// Editor for sine tables
///
struct SineEditor: View {
    @Bindable var model: ColorEditorModel

    var body: some View {
        if case .sine(let table)? = model.draft {
            VStack(alignment: .leading, spacing: 8) {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    ForEach(Array(["Red θ", "Green θ", "Blue θ"].enumerated()), id: \.offset) { channel, label in
                        sliderRow(label, value: Binding(
                            get: { Double(table.thetas[channel]) },
                            set: { model.setSineTheta(Float($0), channel: channel) }
                        ), range: 0...1, step: 0.01)
                    }
                }
                Text("Color channel = 0.5 + 0.5 · sin(2π · (t + θ))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

///
/// Editor for cosine colorings
///
struct CosineEditor: View {
    @Bindable var model: ColorEditorModel

    private struct Parameter: Identifiable {
        let label: String
        let keyPath: WritableKeyPath<CosineColoringParameters, SIMD3<Float>>
        let range: ClosedRange<Double>
        var id: String { label }
    }

    private var parameters: [Parameter] {
        [
            Parameter(label: "Offset", keyPath: \.offset, range: 0...1),
            Parameter(label: "Amplitude", keyPath: \.amplitude, range: 0...1),
            Parameter(label: "Frequency", keyPath: \.frequency, range: 0...4),
            Parameter(label: "Phase", keyPath: \.phase, range: 0...1)
        ]
    }

    private let channels = ["R", "G", "B"]

    var body: some View {
        if case .cosine(let coloring)? = model.draft {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(parameters) { parameter in
                    let keyPath = parameter.keyPath
                    VStack(alignment: .leading, spacing: 4) {
                        Text(parameter.label).font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                            ForEach(0..<3, id: \.self) { channel in
                                sliderRow(channels[channel], value: Binding(
                                    get: { Double(coloring.parameters[keyPath: keyPath][channel]) },
                                    set: { model.setCosineParameter(keyPath, channel: channel, value: Float($0)) }
                                ), range: parameter.range,
                                   step: keyPath == \CosineColoringParameters.frequency && model.cosineWholeFrequencies ? 1 : 0.01)
                            }
                        }
                    }
                }
                Text("Color channel = offset + amplitude · cos(2π · (frequency · t + phase))").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

///
/// Editor for LCH tables
///
struct LCHEditor: View {
    @Bindable var model: ColorEditorModel

    private struct Row: Identifiable {
        let label: String
        let keyPath: WritableKeyPath<LCHParameters, Double>
        let range: ClosedRange<Double>
        let format: String
        var id: String { label }
    }

    private struct RowGroup: Identifiable {
        let title: String
        let rows: [Row]
        var id: String { title }
    }

    private var groups: [RowGroup] {
        [
            RowGroup(title: "Lightness", rows: [
                Row(label: "Minimum", keyPath: \.lumMin, range: 0...100, format: "%.1f"),
                Row(label: "Range", keyPath: \.lumRange, range: 0...100, format: "%.1f"),
                Row(label: "Exponent", keyPath: \.lumExponent, range: 0.5...3, format: "%.2f")
            ]),
            RowGroup(title: "Saturation (chroma)", rows: [
                Row(label: "Base", keyPath: \.satBase, range: 0...130, format: "%.1f"),
                Row(label: "Range", keyPath: \.satRange, range: 0...120, format: "%.1f"),
                Row(label: "Exponent", keyPath: \.satExponent, range: 0.5...3, format: "%.2f")
            ]),
            RowGroup(title: "Hue", rows: [
                Row(label: "Start", keyPath: \.hueStart, range: 0...360, format: "%.0f°"),
                Row(label: "Range", keyPath: \.hueRange, range: -720...720, format: "%.0f°"),
                Row(label: "Exponent", keyPath: \.hueExponent, range: 0.5...3, format: "%.2f")
            ])
        ]
    }

    var body: some View {
        if case .lch(let table)? = model.draft {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.title).font(.headline)
                        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                            ForEach(group.rows) { row in
                                sliderRow(row.label, value: Binding(
                                    get: { table.parameters[keyPath: row.keyPath] },
                                    set: { model.setLCHParameter(row.keyPath, value: $0) }
                                ), range: row.range, format: row.format)
                            }
                        }
                    }
                }
                Text("Exponents < 1 make the value rise quickly for low iteration counts, > 1 for high iteration counts.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

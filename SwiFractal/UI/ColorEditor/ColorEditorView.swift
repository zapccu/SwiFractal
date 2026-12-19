//
//  ColorEditorView.swift
//  SwiFractal
//
//  Created by Dirk Braner on 19.12.26.
//

import SwiftUI
import UniformTypeIdentifiers


///
/// Menu entry, which opens the color editor
///
struct OpenColorEditorButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Color Editor…") {
            openWindow(id: ColorEditorView.windowID)
        }
    }
}

///
/// Color editor window
///
/// Left: list of all colorings (preset, user defined, predefined).
/// Right: editor of the selected coloring with preview.
///
struct ColorEditorView: View {

    /// Id of the color editor window
    static let windowID = "colorEditor"

    @State private var model = ColorEditorModel.shared

    /// Action requested by the user while the draft has unsaved changes
    private enum PendingAction {
        case select(String)
        case newColoring(EnumColoring.Kind)
    }
    
    @State private var pendingAction: PendingAction? = nil
    @State private var showDiscardDialog = false
    @State private var showDeleteDialog = false

    @State private var isImporting = false
    @State private var isExporting = false
    @State private var exportDocument: FractalJSONDocument? = nil

    private var library: ColoringLibrary { model.library }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationSplitViewColumnWidth(min: 200, ideal: 240)
        } detail: {
            if model.draft != nil {
                ColoringDetailView(model: model)
            }
            else {
                ContentUnavailableView("No coloring selected", systemImage: "paintpalette")
            }
        }
        .navigationSubtitle(model.hasChanges && model.isEditable ? "Edited" : "")
        .toolbar { toolbarContent }
        .onAppear { model.selectInitialColoring() }
        .onDisappear { model.editorClosed() }

        // Unsaved changes when selecting another coloring
        .confirmationDialog(
            "Save the changes to \"\(model.draftName)\"?",
            isPresented: $showDiscardDialog, titleVisibility: .visible
        ) {
            if model.canSave {
                Button("Save") {
                    model.save()
                    if !model.hasChanges { performPendingAction() }
                }
            }
            Button("Discard Changes", role: .destructive) { performPendingAction() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text(model.canSave ? "Otherwise your changes are lost." : "The changes can't be saved: \(model.nameProblem ?? "")")
        }

        // Delete
        .confirmationDialog(
            "Delete \"\(model.savedName ?? "")\"?", isPresented: $showDeleteDialog, titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { model.delete() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("The coloring is removed from your colorings. Fractals and presets using it keep their own copy.")
        }

        // Errors
        .alert("Error", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK") { }
        } message: {
            Text(model.errorMessage ?? "")
        }

        // Import / export
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): model.importColorings(from: url)
            case .failure(let error): model.errorMessage = error.localizedDescription
            }
        }
        .fileExporter(isPresented: $isExporting, document: exportDocument, contentType: .json, defaultFilename: "Colorings") { result in
            if case .failure(let error) = result { model.errorMessage = error.localizedDescription }
        }
    }

    //
    // Sidebar
    //

    /// Selection binding. Asks before unsaved changes are discarded.
    private var selection: Binding<String?> {
        Binding(
            get: { model.isNew ? nil : model.savedName },
            set: { name in
                guard let name, name != model.savedName || model.isNew else { return }
                perform(.select(name))
            }
        )
    }

    private var sidebar: some View {
        List(selection: selection) {
            if let loadError = library.loadError {
                Label(loadError, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .font(.caption)
            }
            if model.isNew {
                Section("New") {
                    sidebarRow(model.draftName.isEmpty ? "Unnamed" : model.draftName, coloring: model.draft)
                        .foregroundStyle(.secondary)
                }
            }
            if let presetName = library.presetColoringName {
                Section("Preset") {
                    sidebarRow(presetName, coloring: library.storedColoring(named: presetName)).tag(presetName)
                }
            }
            Section("My colorings") {
                if library.userColoringNames.isEmpty {
                    Text("Clone a coloring or create a new one").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(library.userColoringNames, id: \.self) { name in
                    sidebarRow(name, coloring: library.storedColoring(named: name)).tag(name)
                }
            }
            Section("Predefined") {
                ForEach(library.builtInColoringNames, id: \.self) { name in
                    sidebarRow(name, coloring: library.storedColoring(named: name)).tag(name)
                }
            }
        }
    }

    /// Row of the coloring list
    @ViewBuilder
    private func sidebarRow(_ name: String, coloring: EnumColoring?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).lineLimit(1)
            if let coloring {
                PaletteStrip(colors: ColoringPreview.paletteColors(coloring, maxCount: 128))
                    .frame(height: 8)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
            }
        }
        .padding(.vertical, 2)
    }

    //
    // Toolbar
    //

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            Menu {
                ForEach(EnumColoring.Kind.allCases) { kind in
                    Button(kind.rawValue) { perform(.newColoring(kind)) }
                }
            } label: {
                Label("New", systemImage: "plus")
            }
            .help("Create a new coloring")

            Button {
                model.cloneDraft()
            } label: {
                Label("Clone", systemImage: "plus.square.on.square")
            }
            .disabled(model.draft == nil)
            .help("Create a copy of the selected coloring")

            Button {
                showDeleteDialog = true
            } label: {
                Label("Delete", systemImage: "trash")
            }
            .disabled(model.source != .user)
            .help("Delete the selected coloring")

            Menu {
                Button("Import Colorings…") { isImporting = true }
                Button("Export My Colorings…") {
                    do {
                        exportDocument = FractalJSONDocument(jsonString: try library.exportJSONString())
                        isExporting = true
                    } catch {
                        model.errorMessage = error.localizedDescription
                    }
                }
                .disabled(library.userColorings.isEmpty)
            } label: {
                Label("Import/Export", systemImage: "square.and.arrow.up.on.square")
            }
            .help("Import or export user colorings")
        }
    }

    /// Perform an action, which replaces the draft. Asks before unsaved changes are discarded.
    private func perform(_ action: PendingAction) {
        pendingAction = action
        if model.hasChanges && model.isEditable {
            showDiscardDialog = true
        }
        else {
            performPendingAction()
        }
    }
    
    /// Perform the pending action
    private func performPendingAction() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        switch action {
        case .select(let name): model.load(name)
        case .newColoring(let kind): model.newColoring(kind)
        }
    }
    
}


///
/// Editor of the selected coloring
///
struct ColoringDetailView: View {

    @Bindable var model: ColorEditorModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header

                    if let draft = model.draft {
                        GroupBox("Preview") {
                            ColoringPreview(coloring: draft).padding(4)
                        }
                    }

                    Group {
                        GroupBox("General") { generalSettings.padding(4) }

                        switch model.draft?.kind {
                        case .smooth?: GroupBox("Color points") { ColorPointsEditor(model: model).padding(4) }
                        case .sine?: GroupBox("Sine parameters") { SineEditor(model: model).padding(4) }
                        case .cosine?: GroupBox("Cosine parameters") { CosineEditor(model: model).padding(4) }
                        case .lch?: GroupBox("LCH parameters") { LCHEditor(model: model).padding(4) }
                        case nil: EmptyView()
                        }
                    }
                    .disabled(!model.isEditable)
                }
                .padding()
            }

            Divider()
            bottomBar.padding(10)
        }
    }

    /// Name, kind and read only note
    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                TextField("Name", text: Binding(get: { model.draft?.name ?? "" }, set: { model.setName($0) }))
                    .textFieldStyle(.roundedBorder)
                    .font(.title3)
                    .disabled(!model.isEditable)
                Text(model.draft?.kind.rawValue ?? "")
                    .font(.caption)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.quaternary, in: Capsule())
            }
            if let problem = model.nameProblem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
            if !model.isEditable {
                HStack {
                    Image(systemName: "lock")
                    Text(model.source == .preset
                         ? "Coloring of the current preset. Clone it to keep and change it."
                         : "Predefined coloring, read only. Clone it to make changes.")
                    Spacer()
                    Button("Clone") { model.cloneDraft() }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }

    /// Default color, filament color, number of colors, cycle
    private var generalSettings: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
            GridRow {
                Text("Default color")
                colorPicker(Binding(get: { model.draft?.defColor ?? .black }, set: { model.draft?.defColor = $0 }))
                    .help("Color of the inside of the set and of points without result")
            }
            GridRow {
                Text("Filament color")
                colorPicker(Binding(get: { model.draft?.filamentColor ?? .white }, set: { model.draft?.filamentColor = $0 }))
                    .help("Color of filaments (outside coloring \"Filaments\")")
            }
            if let draft = model.draft, draft.hasColorCount {
                GridRow {
                    Text("Number of colors")
                    HStack {
                        TextField("", value: Binding(get: { draft.colorCount }, set: { model.setColorCount($0) }), format: .number)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                        Stepper("", value: Binding(get: { draft.colorCount }, set: { model.setColorCount($0) }),
                                in: ColorEditorModel.colorCountRange, step: 256)
                            .labelsHidden()
                    }
                }
            }
            GridRow {
                Text("Cycle")
                cycleControl
            }
        }
    }

    /// Cycle option depending on the kind of coloring
    @ViewBuilder
    private var cycleControl: some View {
        switch model.draft?.kind {
        case .smooth?:
            Toggle("Last color = first color", isOn: Binding(get: { model.smoothCyclic }, set: { model.setSmoothCyclic($0) }))
                .disabled(model.visibleColorPoints.count < 2)
                .help("The palette joins up without a visible edge between two cycles")
        case .sine?:
            Text("Always cyclic").foregroundStyle(.secondary)
        case .cosine?:
            Toggle("Whole-number frequencies", isOn: Binding(get: { model.cosineWholeFrequencies }, set: { model.setCosineWholeFrequencies($0) }))
                .help("The palette only joins up without a visible edge, if all frequencies are whole numbers")
        case .lch?:
            Text("Not cyclic").foregroundStyle(.secondary)
        case nil:
            EmptyView()
        }
    }

    /// Show on fractal, revert, save
    private var bottomBar: some View {
        HStack {
            Toggle("Update current fractal", isOn: $model.showOnFractal)
                .toggleStyle(.checkbox)
                .help("Apply the edited coloring to the current fractal while editing")
            if let status = model.statusMessage {
                Text(status).font(.caption).foregroundStyle(.secondary)
                    .task(id: status) {
                        try? await Task.sleep(for: .seconds(3))
                        if model.statusMessage == status { model.statusMessage = nil }
                    }
            }
            Spacer()
            Button(model.isNew ? "Discard" : "Revert") { model.revert() }
                .disabled(!model.hasChanges || !model.isEditable)
            Button("Save") { model.save() }
                .keyboardShortcut("s", modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canSave)
        }
    }

    private func colorPicker(_ binding: Binding<RGBAColor>) -> some View {
        ColorPicker("", selection: Binding(get: { binding.wrappedValue.color }, set: { binding.wrappedValue = RGBAColor(color: $0) }),
                    supportsOpacity: false)
            .labelsHidden()
    }
}

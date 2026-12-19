# Color editor (issue #57)

## Storage

User colorings are stored in **one JSON file**, `Colorings.json`, in the app's Application Support folder:

```
~/Library/Containers/<bundle id>/Data/Library/Application Support/SwiFractal/Colorings.json
```

The app is sandboxed, so a file name set freely in the settings couldn't be opened again at the next
start. The file therefore has a fixed location. Colorings are moved between machines or shared with
**Import Colorings…** and **Export My Colorings…** in the color editor.

Format:

```json
{
  "version": 1,
  "colorings": [ { "smooth": { "smoothColorTable": { ... } } }, ... ]
}
```

The entries are `EnumColoring` values in the same encoding as in exported fractals and presets.

- The file is loaded at program start (`ColoringLibrary.shared`) and written on every save or delete.
- Entries that can't be decoded are skipped. Before the file is written the next time, the original is
  copied to `Colorings.backup.json`. The same happens if the file comes from a newer version.
- Names must be unique across predefined and user colorings. Clashing names (loading, import) get a
  suffix (`Name 2`).
- Fractals and presets contain their own copy of the coloring, so renaming or deleting a user
  coloring doesn't change them.

## Coloring library

`ColoringLibrary` (`Colors/ColoringLibrary.swift`, `@Observable @MainActor`) holds

| Source       | Editable | Origin                                         |
|--------------|----------|------------------------------------------------|
| Predefined   | no       | `FractalAppData.builtInColorings`              |
| My colorings | yes      | `Colorings.json`                               |
| Preset       | no       | coloring of the current preset / imported file |

`FractalAppData.coloringNames`, `coloring(named:)`, `isPresetColoring()` and `addColoring()` delegate to
the library. The coloring picker in the control panel shows the three groups as sections.

## Editor

Menu **Colors ▸ Color Editor…** (⇧⌘K) or the palette button next to the coloring picker opens a
separate window (`ColorEditorView`, state in `ColorEditorModel.shared`).

- The editor works on a copy (draft). Changes are stored only by **Save** (⌘S). **Revert** restores the
  stored version, **Discard** drops a new coloring. Selecting another coloring with unsaved changes asks
  first.
- Closing the editor window with unsaved changes shows a toast in the main window with **Save** and
  **Discard**. Without a choice (timeout), the draft is kept and shown when the editor is opened again.
  Unsaved changes are lost when the app quits.
- **Update current fractal** (checkbox): the draft is applied to the current fractal as *live coloring* and the image is
  redrawn from the existing results (no recalculation). `ContentView` observes
  `ColoringLibrary.liveRevision`. While the live coloring is active, `coloring(named:)` returns it.
- Predefined and preset colorings are read only. **Clone** creates an editable copy, **New** creates a
  coloring of one of the four kinds from a template, **Delete** removes a user coloring.
- Preview: the palette from first to last color, and the colors of 3 cycles as the color mapper
  uses them (shows seams and the forth-and-back mapping of non-cyclic tables).

| Kind         | Parameters                                                        | Number of colors | Cycle                                          |
|--------------|-------------------------------------------------------------------|------------------|------------------------------------------------|
| Color points | evenly spaced points, add/delete/move, linear interpolation       | yes (≥ points)   | toggle: last point = copy of the first point   |
| Sine         | θ R/G/B (0…1)                                                     | yes              | always cyclic                                  |
| Cosine       | offset, amplitude, frequency, phase per R/G/B                     | no (calculated)  | toggle: frequencies are whole numbers          |
| LCH          | lightness/saturation min, range, exponent; hue start, range, exp. | yes              | not cyclic                                     |

All kinds: default color and filament color.

The JSON format of the coloring types is unchanged. A cyclic color point table is still a table whose
first and last color points are identical; the editor hides the last point and keeps it in sync.

//
//  PNGImageDocument.swift
//  SwiFractal
//
//  Export of images as PNG file
//

import SwiftUI
import UniformTypeIdentifiers
import ImageIO


extension CGImage {
    
    /// Encode image as PNG
    /// - Returns: PNG data or nil on error
    var pngData: Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(destination, self, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
    
}

///
/// PNG file document
///
/// The image is encoded when the file is written.
/// Unchecked Sendable: a CGImage is immutable, so it can be encoded on any thread.
///
struct PNGImageDocument: FileDocument, @unchecked Sendable {
    
    static var readableContentTypes: [UTType] { [.png] }
    static var writableContentTypes: [UTType] { [.png] }

    let image: CGImage

    init(image: CGImage) {
        self.image = image
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.image = image
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        guard let data = image.pngData else {
            throw CocoaError(.fileWriteUnknown)
        }
        return FileWrapper(regularFileWithContents: data)
    }
    
}

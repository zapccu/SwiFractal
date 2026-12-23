//
//  SphereProjection.swift
//  SwiFractal
//
//  Sphere projection of an image for the image export (Metal kernel sphereExport in sphere.metal)
//

import SwiftUI
import MetalCompute


///
/// Parameters of the Metal kernel sphereExport.
/// Must match exactly with the Metal struct SphereExportParameters (sphere.h).
///
nonisolated struct SphereExportParameters: MetalArgument {
    var background: SIMD4<Float>    // Color outside of the sphere (RGBA, premultiplied alpha)
    var width: Int32                // Image width
    var height: Int32               // Image height
    var samples: Int32              // Samples per pixel in each direction
    var angle: Float                // Light angle (rad)
    var elevation: Float            // Light elevation (rad)
}

///
/// Sphere projection of images
///
nonisolated enum SphereProjection {
    
    /// Samples per pixel in each direction (anti-aliasing)
    static let samples = 4
    
    /// Error creating the projected image
    struct ImageError: LocalizedError {
        var errorDescription: String? { "The image for the sphere projection can't be created" }
    }
    
    /// Project an image onto a sphere, like the display effect planetEffect
    /// - Parameters:
    ///   - document: Flat image
    ///   - background: Color outside of the sphere
    ///   - angle: Light angle (rad)
    ///   - elevation: Light elevation (rad)
    /// - Returns: Projected image with the same size
    @concurrent static func project(_ document: PNGImageDocument, background: Color.Resolved,
                                    angle: Float, elevation: Float) async throws -> PNGImageDocument {
        let image = document.image
        let width = image.width
        let height = image.height
        
        let metal = try SharedMetal.compute.get()
        let input: MetalBuffer<UInt32> = try metal.makeBuffer(count: width * height)
        let output: MetalBuffer<UInt32> = try metal.makeBuffer(count: width * height)
        
        // Convert the image to the pixel format of the kernel
        guard let inputContext = makeContext(input, width: width, height: height) else { throw ImageError() }
        inputContext.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        inputContext.flush()
        
        let rgb = SIMD3<Float>(background.red, background.green, background.blue).clamped
        let alpha = min(max(background.opacity, 0), 1)
        let parameters = SphereExportParameters(
            background: SIMD4<Float>(rgb * alpha, alpha),
            width: Int32(width), height: Int32(height), samples: Int32(samples),
            angle: angle, elevation: elevation
        )
        
        let kernel = try metal.kernel("sphereExport")
        try await kernel.run(input, parameters, width: width, height: height, into: output)
        
        guard let result = makeContext(output, width: width, height: height)?.makeImage() else { throw ImageError() }
        return PNGImageDocument(image: result)
    }
    
    /// Create a graphics context which uses the memory of a Metal buffer.
    /// Pixel format: sRGB, bytes in order RGBA, premultiplied alpha
    private static func makeContext(_ buffer: MetalBuffer<UInt32>, width: Int, height: Int) -> CGContext? {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGContext(
            data: buffer.pointer.baseAddress, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: width * MemoryLayout<UInt32>.stride, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        )
    }
    
}

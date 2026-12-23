//
//  sphere.metal
//  SwiFractal
//
//  Created by Dirk Braner on 24.08.26.
//


#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
#include "sphere.h"

using namespace metal;

// Display effect. The projection is implemented in sphere.h
[[ stitchable ]]
half4 planetEffect(float2 position, SwiftUI::Layer layer, float2 size,
                    float strength, float angle, float elevation) {
    SpherePoint point = projectSphere(position, size, strength, angle, elevation);
    if (!point.visible) {
        return half4(0.0);
    }

    half4 color = layer.sample(point.samplePos);
    color.rgb *= point.shade;
    color.rgb += half3(point.highlight);

    return color;
}

// Bilinear interpolation of an image. Pixel centers are at (x + 0.5, y + 0.5)
static float4 sampleImage(device const uchar4 *image, int2 size, float2 position) {
    float2 p = position - 0.5f;
    float2 base = floor(p);
    float2 f = p - base;
    int2 p0 = clamp(int2(base), int2(0), size - 1);
    int2 p1 = clamp(int2(base) + 1, int2(0), size - 1);

    float4 c00 = float4(image[p0.y * size.x + p0.x]);
    float4 c10 = float4(image[p0.y * size.x + p1.x]);
    float4 c01 = float4(image[p1.y * size.x + p0.x]);
    float4 c11 = float4(image[p1.y * size.x + p1.x]);

    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y) / 255.0f;
}

// Kernel function for the export of the sphere projection.
// Several samples per pixel are averaged, so the edge of the sphere is smooth.
// - Parameters:
//   - image: Flat image, RGBA with premultiplied alpha
//   - P: Export parameters
//   - result: Projected image, same size and format as image
kernel void sphereExport(device const uchar4 *image,
                         constant SphereExportParameters *P,
                         device uchar4 *result,
                         uint2 index [[ thread_position_in_grid ]])
{
    int2 size = int2(P->width, P->height);
    float4 sum = float4(0.0f);

    for (int y = 0; y < P->samples; y++) {
        for (int x = 0; x < P->samples; x++) {
            float2 position = float2(index) + (float2(x, y) + 0.5f) / float(P->samples);
            SpherePoint point = projectSphere(position, float2(size), 1.0f, P->angle, P->elevation);
            if (point.visible) {
                float4 color = sampleImage(image, size, point.samplePos);
                color.rgb = min(color.rgb * point.shade + point.highlight, color.a);
                sum += color + P->background * (1.0f - color.a);
            }
            else {
                sum += P->background;
            }
        }
    }

    float4 average = sum / float(P->samples * P->samples);
    result[index.y * uint(P->width) + index.x] = uchar4(clamp(average, 0.0f, 1.0f) * 255.0f + 0.5f);
}

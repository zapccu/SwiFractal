//
//  sphere.h
//  SwiFractal
//
//  Sphere projection, shared by the display effect (planetEffect)
//  and the image export (sphereExport)
//

#ifndef __SPHERE_H
#define __SPHERE_H

#include <metal_stdlib>

// Parameters of the export kernel
// This struct must match exactly with the Swift struct SphereExportParameters
struct SphereExportParameters {
    float4 background;          // Color outside of the sphere (RGBA, premultiplied alpha)
    int32_t width;              // Image width
    int32_t height;             // Image height
    int32_t samples;            // Samples per pixel in each direction
    float angle;                // Light angle (rad)
    float elevation;            // Light elevation (rad)
};

// Projection of one image position
struct SpherePoint {
    bool visible;               // False if position is outside of the sphere
    float2 samplePos;           // Corresponding position in the flat image
    float shade;                // Diffuse light, factor for the image color
    float highlight;            // Specular light, added to the image color
};

// Project an image position onto the sphere
// - Parameters:
//   - position: Position in the projected image
//   - size: Image size
//   - strength: 0 = flat image, 1 = sphere
//   - angle: Light angle (rad)
//   - elevation: Light elevation (rad)
inline SpherePoint projectSphere(float2 position, float2 size, float strength, float angle, float elevation) {
    SpherePoint point = { false, float2(0.0f), 0.0f, 0.0f };
    
    float2 center = size * 0.5f;
    float radius = metal::min(size.x, size.y) * 0.5f;
    float2 delta = position - center;
    float dist = metal::length(delta);

    if (dist >= radius) {
        return point;
    }

    float normDist = dist / radius;
    float theta = metal::asin(metal::clamp(normDist, 0.0f, 1.0f));
    float phi = metal::atan2(delta.y, delta.x);

    float newNormDist = metal::mix(normDist, theta / (M_PI_F * 0.5f), strength);
    float2 direction = dist > 0.0001f ? delta / dist : float2(0.0f);

    // Kugel-Normale aus Projektionsgeometrie
    float3 N = float3(metal::sin(theta) * metal::cos(phi), metal::sin(theta) * metal::sin(phi), metal::cos(theta));

    // Lichtvektor aus denselben Parametern wie beim bestehenden Blinn-Phong
    float3 L = metal::normalize(float3(metal::cos(elevation) * metal::cos(angle),
                                       metal::cos(elevation) * metal::sin(angle),
                                       metal::sin(elevation)));
    float3 V = float3(0.0f, 0.0f, 1.0f); // orthografischer Betrachter
    float3 H = metal::normalize(L + V);

    float diffuse = metal::max(metal::dot(N, L), 0.0f);
    float specular = metal::pow(metal::max(metal::dot(N, H), 0.0f), 32.0f);

    point.visible = true;
    point.samplePos = center + direction * newNormDist * radius;
    point.shade = metal::mix(1.0f, 0.1f + 0.9f * diffuse, strength);
    point.highlight = specular * 0.3f * strength;
    return point;
}

#endif

//
//  perturbation.metal
//  SwiFractal
//
//  Mandelbrot set with perturbation and series approximation on the GPU.
//  Same algorithm as calculatePointZ2PT (FractalCalc+IterPert.swift):
//
//    δz' = (2·Z_ref + δz)·δz + δc,   Z = Z_ref + δz
//
//  δz, δc and the derivative D are c64e values (c64 mantissa, int exponent), so the deltas
//  are not limited by the float exponent range. The reference orbit and the full Z are c64.
//  Rebasing (|Z| < |δz| or end of reference orbit) avoids glitches.
//
//  Interior: only default color and fast orbit detection are supported. Cycle verification
//  (Newton) needs the full C, which can't be represented in Metal at perturbation zoom depths.
//

#include <metal_stdlib>
#include <c64.h>
#include "mandelbrot.h"
#include "c64e.h"

using namespace metal;


// Perturbation parameters
// This struct must match exactly with the Swift struct MetalPTParameters
struct PTParameters {
    int32_t width;          // Image width (oversampled), x = index % width, y = index / width
    int32_t refCount;       // Number of elements of the reference orbit
    int32_t skipIndex;      // Number of iterations replaced by the series approximation (0 = no SA)
    int32_t reserved;       // Padding
    ExpComplex saA;         // Scaled SA coefficients A·r, B·r², C·r³
    ExpComplex saB;
    ExpComplex saC;
    ExpReal invRadius;      // 1 / r, SA scaling radius r = largest |Δc|
};

// Unit vector in direction Z / D. D is given by its mantissa, the exponent doesn't change the direction.
static inline c64 normalPT(c64 Z, c64 D) {
    c64 u = Z / D;
    f64 len = abs(u);
    return len > f64(0.0f) ? (u / len) : c64(0.0f);
}

// Perturbation iteration of one point
// - Parameters:
//   - dC: Distance of the point to the reference point
//   - refOrbit: Reference orbit
//   - MP: Compute parameters
//   - PT: Perturbation parameters
// - Returns: Mandelbrot result
MandelbrotResult iteratePT(c64e dC, device const float4 *refOrbit,
                           constant MetalComputeParameters *MP, constant PTParameters *PT) {

    f64 stripeAvg = 0.0;        // Stripe average value
    f64 stripet = 0.0;          // Current stripe value

    // Convert Float2 values to f64
    f64 logPixel = f64(MP->logPixel);
    f64 invDistThreshold = f64(MP->invDistThreshold);
    f64 logBailout = f64(MP->logBailout);
    f64 stripes = f64(MP->stripes);
    f64 stripeSig = f64(MP->stripeSig);
    f64 fastOrbitTolerance = f64(MP->fastOrbitTolerance);
    
    int maxRefIter = PT->refCount - 1;
    int skipIndex = min(PT->skipIndex, MP->iterations);
    
    // Start values. Without SA: Z = 0, δz = 0, D = 0 at iteration 0.
    // With SA the iteration starts at skipIndex with δz and D from the series.
    // The coefficients are scaled (a = A·r, b = B·r², c = C·r³), with u = Δc / r:
    //   δz = a·u + b·u² + c·u³,  D = (a + 2·b·u + 3·c·u²) / r
    c64e dZ = { c64(), 0 };
    c64e D = { c64(), 0 };
    if (skipIndex > 0) {
        c64e a = c64e_make(PT->saA);
        c64e b = c64e_make(PT->saB);
        c64e c = c64e_make(PT->saC);
        c64e invR = c64e_make(PT->invRadius, ExpReal{ F2_ZERO, 0, 0 });
        c64e u = dC * invR;
        c64e u2 = sqr(u);
        dZ = a * u + b * u2 + c * u2 * u;
        D = (a + 2.0f * (b * u) + 3.0f * (c * u2)) * invR;
    }
    
    int refIndex = skipIndex;
    c64 Z = c64(refOrbit[refIndex]) + c64e_toC64(dZ);
    f64 nZ = 0.0;
    
    // Fast orbit detection
    c64 Z1 = Z;
    bool hasZ1 = false;
    int period = 0;
    int orbitLength = clamp(MP->orbitLength, 1, MAX_ORBIT_LENGTH);
    
    int i;
    
    for (i = skipIndex; i <= MP->iterations; i++) {
        // Derivation D of old Z: D = 2·D·Z + 1
        D = D * (Z + Z) + 1.0f;
        
        // Iteration step: δz = (2·Z_ref + δz)·δz + δc
        c64 zRef = c64(refOrbit[refIndex]);
        dZ = (dZ + (zRef + zRef)) * dZ + dC;
        refIndex++;
        Z = c64(refOrbit[refIndex]) + c64e_toC64(dZ);
        
        if (MP->bStripes) {
            stripet = (sin(stripes * atan2(Z.imaginary(), Z.real())) + 1.0) * 0.5;
        }
        
        nZ = norm(Z);
        
        if (flt(nZ) > MP->bailout) {
            f64 logAbsZ = log(nZ) * 0.5;
            
            // Smooth iteration value
            f64 smoothIter = -log(logAbsZ / logBailout) * F64_1_LOG2;
            
            // Normal, exterior distance, filaments. |D| is calculated in log space,
            // because D can exceed the float range at perturbation zoom depths.
            f64 logPixelDist = f64(FLT_MAX);
            f64 filamentStrength = 0.0;
            c64 normal = 0.0;
            f64 dLength = abs(D.m);
            if (dLength > f64(0.0f)) {
                normal = normalPT(Z, D.m);
                
                f64 logAbsD = c64e_logAbs(D);
                // log(distance) = log(|Z| * log|Z| * 2) - log|D|
                f64 logDist = log(sqrt(nZ) * logAbsZ * 2.0) - logAbsD;
                logPixelDist = logDist - logPixel;
                
                // Filament: ratio = distance * invDistThreshold, in log space
                f64 logRatio = logDist + log(invDistThreshold);
                f64 ratio = (flt(logRatio) < -80.0f) ? f64(0.0) : exp(logRatio);
                f64 t = min(max(1.5 - ratio, 0.0), 1.0);
                filamentStrength = t * t * (3.0 - 2.0 * t);
            }
            
            // Stripes
            if (MP->bStripes) {
                f64 frac = max(min(smoothIter, 1.0), 0.0);
                
                // Exponential moving average
                stripeAvg = (stripeAvg * (1.0 + frac * (stripeSig-1.0)) + stripet * frac * (1.0 - stripeSig));
                
                // BIAS correction. The series approximation replaces the first skipIndex iterations
                stripeAvg = stripeAvg / (1.0 - pow(stripeSig, i - skipIndex) * (1.0 + frac * (stripeSig - 1.0)));
            }
            
            smoothIter += float(i);
            
            // Not finite values: return flag = R_ERROR (red color on CPU side)
            if (!isfinite(nZ.v.x) || !isfinite(dLength.v.x) || !isfinite(normal.real().v.x)) {
                return { smoothIter.v, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, R_ERROR };
            }
            
            return {
                smoothIter.v,                           // smoothIter
                nZ.v,                                   // norm of last Z
                normal.real().v, normal.imaginary().v,  // normal.real, normal imaginary
                logPixelDist.v,                         // logarithm of distance
                stripeAvg.v,                            // stripe average value
                filamentStrength.v,                     // filament
                R_BAILOUT                               // flag
            };
        }
        
        // Fast orbit detection on the full Z
        if (MP->colorizeInside == CI_FAST_ORBITS) {
            if (hasZ1 && norm(Z - Z1) < fastOrbitTolerance) {
                return {
                    flt2(float(i)),             // smoothIter
                    F2_ZERO,                    // nZ
                    F2_ZERO, F2_ZERO,           // normal
                    flt2(float(period)),        // distance = period
                    F2_ZERO,                    // stripeAvg
                    F2_ZERO,                    // filament
                    R_INSIDE
                };
            }
            period++;
            if (period > orbitLength) {
                period = 0;
                Z1 = Z;
                hasZ1 = true;
            }
        }
        
        if (MP->bStripes) {
            // Exponential moving average of stripe value, weight stripeSig on the previous average.
            // Same as expMovAvg(previousAvg:smooth:newValue:) in Statistics.swift
            stripeAvg = stripeAvg * stripeSig + stripet * (1 - stripeSig);
        }
        
        // Rebasing: if the delta is larger than Z, or if the reference orbit has escaped,
        // continue with δz = Z at the beginning of the same reference orbit
        if (refIndex >= maxRefIter || c64e_normGreater(dZ, nZ)) {
            dZ = c64e_make(Z);
            refIndex = 0;
        }
    }
    
    return {
        flt2(float(i)),     // smoothIter
        F2_ZERO,            // norm of last Z
        F2_ZERO, F2_ZERO,   // normal.real, normal.imag
        F2_ZERO,            // distance
        F2_ZERO,            // stripeAvg
        F2_ZERO,            // filament
        R_MAX_ITERATIONS    // flag
    };
}

// Kernel function for Mandelbrot calculation with perturbation
// - Parameters:
//   - deltaReal: Real parts of Δc, one per column
//   - deltaImag: Imaginary parts of Δc, one per row
//   - refOrbit: Reference orbit
//   - MP: Compute parameters
//   - PT: Perturbation parameters
//   - resultArray: Array with calculation results
kernel void mandelbrotPT(device const ExpReal *deltaReal,
                         device const ExpReal *deltaImag,
                         device const float4 *refOrbit,
                         constant MetalComputeParameters *MP,
                         constant PTParameters *PT,
                         device MandelbrotResult *resultArray,
                         uint   index [[ thread_position_in_grid ]])
{
    int x = int(index) % PT->width;
    int y = int(index) / PT->width;
    c64e dC = c64e_make(deltaReal[x], deltaImag[y]);
    resultArray[index] = iteratePT(dC, refOrbit, MP, PT);
}
